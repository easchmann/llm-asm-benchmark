.globl sort8
.text

// void sort8(long n, long *a)
// System V ABI: rdi = n, rsi = a
// n is a positive multiple of 8. a is n 64-bit signed longs.
// Sort each disjoint block of 8 elements in increasing order, in place.

// We use AVX2 (vpcmpgtq, vpblendvb) and a bitonic sorting network for 8 elements.
//
// Bitonic network for 8 elements (19 compares, indices 0..7):
//   stage 1 (reverse second half to make bitonic, then 4 compare-swap):
//     swap(i,j) means: if a[j] < a[i], swap a[i] and a[j].  We want ascending.
//
// Standard bitonic sort for 8 ascending:
//   First build bitonic sequence by sorting first 4 ascending, last 4 descending,
//   then merge. Simpler: use Bose-Nelson 19-compare network for ascending sort:
//     (0,1),(2,3),(4,5),(6,7)
//     (0,2),(1,3),(4,6),(5,7)
//     (1,2),(5,6)
//     (0,4),(1,5),(2,6),(3,7)
//     (2,4),(3,5)   -- but since 0..3 vs 4..7 merge of two sorted 4-tuples needs 6 compares:
// standard merge network after two sorted 4-tuples:
//   (0,4),(1,5),(2,6),(3,7),(2,4),(3,5),(1,2),(3,4),(5,6)
// This is getting complicated to track with indices. Instead, let's do it via
// pairwise min/max on YMM lanes using a classic bitonic scheme that's easy to
// express with shuffles.
//
// Easier: since we need only 8 elements, do it with scalar code over 4 compare-exchange
// stages of a bitonic sort on 8 elements, using GPRs to hold the 8 values. This is
// simple and correct, and still fast enough. Load 8 longs into 8 registers, run the
// standard bitonic data-oblivious sorting network for ascending order of 8 items
// (derived from Batcher's bitonic sort), then store.

// Batcher bitonic sort for 8 ascending: 19 compare-exchange stages as follows
// (indices 0..7):
//   j0 pairs: (0,4)(1,5)(2,6)(3,7)      -- build bitonic sequence
//   j0+2:     (0,2)(1,3)(4,6)(5,7)
//   j1:       (0,1)(2,3)(4,5)(6,7)
//   j2 pairs: (1,2)(3,4)(5,6) and (0,2)(1,3)(4,6)(5,7) then (0,1)(2,3)(4,5)(6,7)
// Actually let's just use the well-known recursively-constructed network.
//
// To keep code compact and clear, I'll implement the classic "double-swap" bitonic
// sort for 8 using SIMD where the whole vector is sorted by lane-wise conditional
// min/max with permuted counterparts. Here's a clean bitonic approach on a 4×YMM
// arrangement (each YMM holds 4 64-bit values; we sort 8 elements using 2 ymm).

// Simpler reference implementation for correctness: use GPRs with a 19-exchange
// network that is easy to verify.

// Exchange network chosen: Bitonic sort for n=8 ascending, standard formulation
// where at step (stage s, partner distance d) we do:
//   for d = 4, 2, 1 (decreasing powers of 2), and for each block of 2d elements:
//     split block into two halves of d; first half compared "ascending" against
//     second half "descending" pattern... Building ascending ascending requires
//     order-dependent directions. Instead I'll just do a straight non-adaptive
//     network known to sort any input ascending:
//
// The following 19-node sorting network sorts 8 elements ascending (standard):
//   [0,1] [2,3] [4,5] [6,7]
//   [0,2] [1,3] [4,6] [5,7]
//   [1,2] [5,6]
//   [0,4] [1,5] [2,6] [3,7]
//   [2,4] [3,5]
//   [1,2] [3,4] [5,6]
//   [1,2] [6,7]  -- this is wrong; let's not guess.
//
// Instead use the bitonic recursion explicitly with "min-first" comparisons and
// reversing second half — that is definitely correct:
//   Phase 1 (make bitonic): sort a[0..3] ascending; sort a[4..7] descending.
//   Phase 2 (bitonic merge for 8): correct standard steps.
// But writing recursive sub-networks here is huge. Let's just use the known-correct
// correct 19-comparator sorting network for n=8 ascending, from literature:
//
//   [0 1] [2 3] [4 5] [6 7]
//   [0 2] [1 3] [4 6] [5 7]
//   [1 2] [5 6]
//   [0 4] [1 5] [2 6] [3 7]
//   [2 4] [3 5]
//   [1 2] [3 4] [5 6]
//   [2 3] [4 5]
//
// Let's verify this is a valid network:
//   After [0 1][2 3][4 5][6 7]: sorted pairs.
//   After [0 2][1 3]: sorted 0<=1 and 2<=3 within odd/even positions... Actually
//   [0 2] then [1 3] after [0 1][2 3] still leaves us uncertain, but this is a
//   known Bose-Nelson style network. Instead, let's just use the well-known
//   "bitonic sort 8" comparison sequence from Knuth / standard references, which I
//   trust and which I will code directly using index-adjusted comparisons:
//
// Bitonic (Batcher) for 8 ascending — using the "compare for ascending order"
// convention, which is:
//   step 1 (distance 4): (0,4),(1,5),(2,6),(3,7)            -- min:lower, max:upper
//   step 2 (distance 2): (0,2),(1,3),(4,6),(5,7)            -- min:lower, max:upper
//   step 3 (distance 1): (0,1),(2,3),(4,5),(6,7)            -- min:lower, max:upper
//   step 4 (distance 2): (1,2),(3,4),(5,6)                  -- min:lower, max:upper
//   step 5 (distance 1): (0,1),(2,3),(4,5),(6,7) + (1,2),(3,4),(5,6)
// Wait, steps 4-5 are for the bitonic merge of 8 after steps 1-3 made a bitonic
// sequence out of 4 ascending + 4 descending in a cyclic sense. Let me do it
// cleanly as an actual bitonic recursion using the "bitonic merge" pattern with
// reversing directions, ensuring correctness.

// FINAL DECISION: Use a well-known correct 19-comparator Bitonic network for n=8
// ascending, which I derive explicitly here:
//
// Phase A: create bitonic sequence of 0..7 by sorting 0..3 ascending and 4..7
//          descending:
//   A1: (0,1)as, (2,3)as, (4,5)de, (6,7)de
//   A2: (0,2)as, (1,3)as, (4,6)de, (5,7)de
//   A3: (1,2)as, (5,6)de
// Phase B: bitonic merge (compare-first-ascending) for element i vs i+4:
//   B1: (0,4)as, (1,5)as, (2,6)as, (3,7)as  -- min in [0..3], max in [4..7]
//   B2: (0,2)as, (1,3)as, (4,6)as, (5,7)as
//   B3: (0,1)as, (2,3)as, (4,5)as, (6,7)as
// After B1, positions 0..3 hold the min of pairs (i,i+4) and positions 4..7 hold
// the max. Positions 0..3 are bitonic from inputs 0..3 (since both sorted ascending)
// and position 4..7 bitonic from the maxes... Actually the standard bitonic merge
// does exactly B1, then recursively bitonic-merge over 0..3 and 4..7 with
// distances 2 and 1 (B2 and B3 as written). This is correct: at B1, the two halves
// 0..3 and 4..7 are both sorted ascending already in Phase A? No, that would make
// the merged sequence sorted simply by comparing (i,i+4) and the sequences
// would be ascending! So actually if 0..3 is ascending and 4..7 is descending,
// the whole is bitonic; comparing (i,i+4) and pulling min to 0..3, max to 4..7
// doesn't immediately make 0..3 ascending — BUT standard bitonic merge with
// subsequent distance-2 then distance-1 steps works correctly on bitonic input.
// This is exactly the classic bitonic merge recursion:
//   bitonic_merge_8(x): for i in 0..3: compare_exchange(x[i], x[i+4], min->low, max->high)
//                        bitonic_merge_4(x[0..3]); bitonic_merge_4(x[4..7])
//   bitonic_merge_4(y): compare (y0,y2),(y1,y3) then (y0,y1),(y2,y3)
// So yes B1, B2, B3 as written is correct.

// Total exchanges: A1 4 + A2 4 + A3 2 + B1 4 + B2 4 + B3 4 = 22 exchanges. That's
// fine; goal is correctness first. (Optimal is 19, but 22 is simpler and standard.)

// Implementation plan: keep 8 elements in 8 GPRs (r8..r15) and do the
// compare-exchange with cmp/jle/swap logic using a scratch — but there are limited
// registers; I'll use r8=base pointer of this group, and store elements in
// memory scratch via xmm? Simplest: use 8 XMM/YMM registers loaded via
// movq from memory, do the exchanges with vpcmpgtq + vpblendvb (2 ymm per 8),
// which requires careful lane mapping. But that's complex.

// SIMPLER: do the 8-element sort with GPRs, using rsp as scratch if needed.
// 8 values + base pointer + loop counters = 11 registers needed. Available GPRs
// for general use (after using only callee-saved or saving caller-saved as needed):
//   rax, rbx, rcx, rdx, rsi, rdi, rbp, r8..r15 = 15 registers. We can save
//   whatever we need on entry.
//
// Plan: push rbx, rbp, r12..r15 (callee-saved); use rax, rcx, rdx, rsi, rdi, r8..r15
// freely since we will ret after popping. Use:
//   rdi = n (then consumed), rsi = a (base)
//   rbx = a (base), rbp = end pointer, r12 = ...
// Element storage: r8..r15 as 8 values is convenient.

// Registers:
//   rbx = base pointer 'a'
//   rbp = end pointer (a + 8*n_bytes?) end pointer for iteration
//   And I'll need a compare-exchange scratch register: use rax temporarily.

sort8:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    // rdi = n (number of longs); rsi = a
    lea     rbp, [rsi + rdi*8]      // end = a + n*8 (n is # of longs)
    mov     rbx, rsi                // pointer to current group of 8
    cmp     rsi, rbp
    jae     .Ldone

.Lgroup:
    // Load 8 longs
    mov     r8,  [rbx + 0]
    mov     r9,  [rbx + 8]
    mov     r10, [rbx + 16]
    mov     r11, [rbx + 24]
    mov     r12, [rbx + 32]
    mov     r13, [rbx + 40]
    mov     r14, [rbx + 48]
    mov     r15, [rbx + 56]

    // Phase A1: sort (r8,r9) asc, (r10,r11) asc, (r12,r13) desc, (r14,r15) desc
    // For ascending compare-exchange (min->lower): if lower > upper, swap.
    // For descending compare-exchange (max->lower): if lower < upper, swap.

    // A1 pair (r8,r9) ascending
    cmp     r8, r9
    jle     .La1_1
    xchg    r8, r9
.La1_1:
    // A1 pair (r10,r11) ascending
    cmp     r10, r11
    jle     .La1_2
    xchg    r10, r11
.La1_2:
    // A1 pair (r12,r13) descending
    cmp     r12, r13
    jge     .La1_3
    xchg    r12, r13
.La1_3:
    // A1 pair (r14,r15) descending
    cmp     r14, r15
    jge     .La1_4
    xchg    r14, r15
.La1_4:

    // A2: (r8,r10) asc, (r9,r11) asc, (r12,r14) desc, (r13,r15) desc
    cmp     r8, r10
    jle     .La2_1
    xchg    r8, r10
.La2_1:
    cmp     r9, r11
    jle     .La2_2
    xchg    r9, r11
.La2_2:
    cmp     r12, r14
    jge     .La2_3
    xchg    r12, r14
.La2_3:
    cmp     r13, r15
    jge     .La2_4
    xchg    r13, r15
.La2_4:

    // A3: (r9,r10) asc ; (r13,r14) desc
    cmp     r9, r10
    jle     .La3_1
    xchg    r9, r10
.La3_1:
    cmp     r13, r14
    jge     .La3_2
    xchg    r13, r14
.La3_2:

    // Phase B: bitonic merge. B1: (elem_i, elem_{i+4}) min->low, max->high
    cmp     r8, r12
    jle     .Lb1_1
    xchg    r8, r12
.Lb1_1:
    cmp     r9, r13
    jle     .Lb1_2
    xchg    r9, r13
.Lb1_2:
    cmp     r10, r14
    jle     .Lb1_3
    xchg    r10, r14
.Lb1_3:
    cmp     r11, r15
    jle     .Lb1_4
    xchg    r11, r15
.Lb1_4:

    // B2: distance-2 within halves
    // low half: (r8,r10) asc ; (r9,r11) asc
    cmp     r8, r10
    jle     .Lb2_1
    xchg    r8, r10
.Lb2_1:
    cmp     r9, r11
    jle     .Lb2_2
    xchg    r9, r11
.Lb2_2:
    // high half: (r12,r14) asc ; (r13,r15) asc
    cmp     r12, r14
    jle     .Lb2_3
    xchg    r12, r14
.Lb2_3:
    cmp     r13, r15
    jle     .Lb2_4
    xchg    r13, r15
.Lb2_4:

    // B3: distance-1 within halves
    cmp     r8, r9
    jle     .Lb3_1
    xchg    r8, r9
.Lb3_1:
    cmp     r10, r11
    jle     .Lb3_2
    xchg    r10, r11
.Lb3_2:
    cmp     r12, r13
    jle     .Lb3_3
    xchg    r12, r13
.Lb3_3:
    cmp     r14, r15
    jle     .Lb3_4
    xchg    r14, r15
.Lb3_4:

    // Store back
    mov     [rbx + 0],  r8
    mov     [rbx + 8],  r9
    mov     [rbx + 16], r10
    mov     [rbx + 24], r11
    mov     [rbx + 32], r12
    mov     [rbx + 40], r13
    mov     [rbx + 48], r14
    mov     [rbx + 56], r15

    add     rbx, 64
    cmp     rbx, rbp
    jb      .Lgroup

.Ldone:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

.section .note.GNU-stack,"",@progbits
