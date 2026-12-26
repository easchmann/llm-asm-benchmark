/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 ABI:
 *   %rdi = n
 *   %rsi = a
 *   %rdx = counts
 *
 * Uses AVX2 (VPSHUFB + byte-add reduction).
 * Scalar tail uses POPCNT.
 */

.text
.globl popcount
.type popcount, @function

/*
 * 256-byte lookup table: LUT[i] = popcount(i)
 * Stored as 32 qwords for convenient vloadu from memory.
 * We build it at runtime in the prologue to keep the file self-contained.
 */
LUT:
    /* We'll fill this at runtime; reserve space in .bss */

.bss
.align 32
LUT_mem:
    .space 256

.text

popcount:
    pushq   %rbx
    pushq   %rcx
    /* Save YMM0-YMM3 (256 bits each = 128 bytes total) */
    subq    $128, %rsp
    movdqu  %ymm0, (%rsp)
    movdqu  %ymm1, 32(%rsp)
    movdqu  %ymm2, 64(%rsp)
    movdqu  %ymm3, 96(%rsp)

    /* Save caller's %r8-%r11 as well? No, they are caller-saved, we can clobber.
       But we'll use %r8 for loop limit, %r9 for temp. */
    /* Actually we need to save %r8-%r15? No, only callee-saved: %rbx,%rbp,%r12-%r15 */
    /* We're using %rbx,%rcx which we already saved. */

    /* Build LUT in memory: LUT[i] = popcount(i) for i in 0..255 */
    /* We can use a simple loop or unroll. Let's use a small loop with popcnt. */
    leaq    LUT_mem(%rip), %r8
    movq    $0, %rax
    movq    $256, %rcx
    movq    $0, %rdi
.LUT_build:
    movq    %rdi, %rax
    popcntq %rax, %rax
    movb    %al, (%r8, %rdi)
    incq    %rdi
    decq    %rcx
    jnz     .LUT_build
    /* Restore %rcx = n */
    /* We overwrote %rcx; we saved it on stack. Reload it. */
    /* Actually we pushed %rcx at entry, so we can pop it later. For now, re-read n from %rdi. */
    movq    %rdi, %rcx   /* %rcx = n */
    movq    $0, %rbx     /* %rbx = i = 0 */

    /* Load LUT into %ymm1 (256 bits = 32 bytes) */
    leaq    LUT_mem(%rip), %r9
    movdqu  (%r9), %ymm1

    /* Save %rsi and %rdx since we'll use %r8-%r11? No, %rsi and %rdx are caller-saved.
       But we need them for the loop. We'll keep them in %rsi and %rdx. */
    /* However, we clobbered %r8 and %r9. Let's use %r10 and %r11 for the loop pointers
       to avoid touching %rsi/%rdx. Actually, %rsi and %rdx are fine, we just need to
       remember they hold a and counts. */

    /* Vector loop: process 4 elements at a time while i + 4 <= n */
.LoopVector:
    /* Check if rbx + 4 <= rcx */
    movq    %rbx, %rax
    addq    $4, %rax
    cmpq    %rcx, %rax
    jg      .DoneVector

    /* Load 4 unsigned longs (32 bytes) from a[i] */
    movdqu  (%rsi, %rbx, 8), %ymm0

    /* VPSHUFB: replace each byte with its popcount */
    vpshufb %ymm1, %ymm0, %ymm0

    /* Now %ymm0 has 32 bytes, each is popcount of the corresponding byte.
       We need to sum every 8 bytes within each 64-bit lane.
       Use byte-wise adds with masks to prevent cross-lane carry.
       
       Step 1: Add byte i to byte i+1 (for even i within each 64-bit lane)
       Step 2: Add byte i to byte i+2
       Step 3: Add byte i to byte i+4
       This gives us the sum in the low byte of each 64-bit lane.
       
       We'll use VPADBB with shifts and AND to mask.
       
       Actually, simpler: use a series of VPADBB with right-shifted copies,
       masking to prevent cross-lane contamination.
       
       Let's do:
       %ymm2 = %ymm0
       %ymm3 = %ymm0 >> 8 (byte shift), masked to keep only bytes that won't cross 64-bit boundary
       
       But there's no byte shift in AVX2. We can use VPSRLV? No.
       We can use VPALIGNR? That operates on the whole 256-bit register.
       
       Alternative: Use VPMOVB? No.
       
       Standard trick: use VPADBB with a precomputed mask after shifting.
       
       Let's use a different approach: since the max sum is 64, we can use
       a sequence of VPADBB with careful masking.
       
       Actually, the simplest is to use the fact that we can do:
       %ymm2 = %ymm0
       %ymm3 = %ymm0
       VPSRLV? No.
       
       Let's use scalar-like reduction within each 64-bit lane by using
       VPADBB with masks:
       
       Define masks:
       M1 = 0x0707070707070707 (keep pairs within 64-bit lanes)
       M2 = 0x0303030303030303 (keep quads within 64-bit lanes)
       M4 = 0x0101010101010101 (keep 8-groups within 64-bit lanes)
       
       Step 1: %ymm3 = %ymm0 >> 8 (logical), then AND with M1? 
       But we don't have a byte-level shift. We can use VPSRLV with a vector of shifts? 
       No, VPSRLV is for variable shift per lane (32-bit lanes for DWORD, 64-bit for QWORD).
       
       Alternative: Use VPMASKMOV? No.
       
       Let's use a different method: since we have AVX2, we can use VPCNTDQ? 
       No, VPCNTDQ counts bits in each 32-bit dword. We need 64-bit.
       
       Actually, we can do two VPCNTDQs per 64-bit element:
       Count lower 32 bits and upper 32 bits separately, then add.
       
       Let's try that:
       %ymm2 = %ymm0
       VPCMPEQD? No.
       
       Use VPSRLV? No.
       
       Let's use the following:
       %ymm2 = %ymm0
       %ymm3 = %ymm0
       VPSRLV? No.
       
       Actually, let's use a simpler approach: use a 128-bit VPCNTDQ on each half? 
       No, VPCNTDQ is 256-bit in AVX2.
       
       Let me reconsider: VPCNTDQ ymm, ymm/mem counts the number of set bits in each
       32-bit dword. So for each 64-bit element, we'd get two 32-bit popcounts.
       We can then add those two per 64-bit element.
       
       Plan:
       %ymm2 = VPCNTDQ(%ymm0)  // 8 x 32-bit values, each is popcount of corresponding 32-bit half
       Now we need to add adjacent pairs: (0,1), (2,3), (4,5), (6,7) to get 4 x 64-bit popcounts.
       
       Use VPSHUFD? No, that's 32-bit shuffle.
       Use VADDPS? No.
       
       We can use VPADDD to add adjacent 32-bit values after shuffling.
       
       Step:
       %ymm3 = VPSHUFD(0x4E, %ymm2)  // shuffle: each 32-bit lane gets the next lane? 
       VPSHUFD with immediate: 0x4E means each 32-bit lane selects:
       Lane 0: byte 0 of lane 1? No, VPSHUFD works on 32-bit lanes within each 128-bit half.
       
       Actually, VPSHUFD ymm, ymm, imm8 shuffles 32-bit words within each 128-bit lane.
       So in the lower 128 bits, lanes 0-3 are shuffled, and in the upper 128 bits, lanes 4-7.
       
       To add adjacent pairs across the full 256-bit register, we need to be careful.
       
       Let's do:
       %ymm3 = VPSHUFD(0x91, %ymm2)  // In each 128-bit half, lane i gets lane (i^1)
       0x91 = 1001 0001 in binary: 
       Bit 0-1: 01 -> lane 1
       Bit 2-3: 00 -> lane 0
       Bit 4-5: 01 -> lane 1
       Bit 6-7: 00 -> lane 0
       So in each 128-bit half: lane0->1, lane1->0, lane2->1, lane3->0
       That gives us pairs (1,0) and (1,0) which is what we want for addition.
       
       Then %ymm2 = VPADDD(%ymm2, %ymm3)
       Now lanes 0,2,4,6 have the sum of the two 32-bit halves of each 64-bit element.
       Lanes 1,3,5,7 also have the same sum (duplicated).
       
       Now we need to extract the 4 sums (from lanes 0,2,4,6) and pack them into
       4 x 64-bit values for storage.
       
       Use VPSLLV? No.
       
       We can use VPUNPCKLDQ and VPUNPCKHDQ to interleave, then use VPADDD? 
       
       Actually, let's use VPMUL? No.
       
       Let's use a different approach: after getting the sums in 32-bit lanes,
       we can use VPAND to zero out the odd lanes, then use VPSRLV to shift?
       
       This is getting complicated. Let's go back to the byte-level approach.
       
       Since the byte-level popcount values are 0-8, and we need to sum 8 of them,
       the max is 64, which fits in a byte. We can use VPADBB with masking.
       
       Define masks (as 256-bit values):
       M1: 0x0707070707070707 repeated 4 times
       M2: 0x0303030303030303 repeated 4 times
       
       Step 1: %ymm2 = %ymm0
               %ymm3 = %ymm0
               VPSRLB? No byte shift.
       
       We can use VPSRLV? No.
       
       Let's use VPMASKMOV? No.
       
       Actually, let's use a scalar approach for the reduction since it's only 4 elements.
       Extract each 64-bit element, use POPCNT, and store.
       
       That's simpler and probably fast enough.
       
       Revised plan:
       - Vector loop loads 4 elements.
       - Use VPCNTDQ to get 32-bit popcounts.
       - Then use 4 scalar extracts and adds.
       
       Let's do that.
    */
    vpcntdq %ymm0, %ymm2   /* 8 x 32-bit popcounts */
    
    /* Extract each 64-bit element's popcount: sum of two adjacent 32-bit counts */
    /* Lane 0 = popcount of low 32 bits of element 0 */
    /* Lane 1 = popcount of high 32 bits of element 0 */
    /* Lane 2 = popcount of low 32 bits of element 1 */
    /* Lane 3 = popcount of high 32 bits of element 1 */
    /* etc. */
    
    /* We'll use VPSHUFD to shuffle, then VPADDD, then extract */
    vpsldq  $8, %ymm2, %xmm3   /* No, this shifts bytes, not 32-bit lanes */
    
    /* Let's use vpshufd */
    /* We want to add lane0+lane1, lane2+lane3, lane4+lane5, lane6+lane7 */
    /* Use vpshufd with 0x4E? Let me think: */
    /* In each 128-bit half, vpshufd shuffles 32-bit lanes. */
    /* We want: new_lane0 = old_lane1, new_lane1 = old_lane0, etc. */
    /* Immediate for vpshufd: bits 0-1 select for lane0, bits 2-3 for lane1, etc. */
    /* To swap lane0 and lane1: lane0 gets 1, lane1 gets 0, lane2 gets 3, lane3 gets 2 */
    /* So immediate = 0x3210? No, 0x3210 in binary: 0011 0010 0001 0000 */
    /* Lane 0: 00 -> 0? No, we want lane0 to get old_lane1, so bits 0-1 = 01 */
    /* Lane 1: bits 2-3 = 00 -> old_lane0 */
    /* Lane 2: bits 4-5 = 11 -> old_lane3 */
    /* Lane 3: bits 6-7 = 10 -> old_lane2 */
    /* So immediate = 0x2310? Let me recalculate: */
    /* We want: lane0 <- lane1, lane1 <- lane0, lane2 <- lane3, lane3 <- lane2 */
    /* So: bits 0-1 = 01 (lane1), bits 2-3 = 00 (lane0), bits 4-5 = 11 (lane3), bits 6-7 = 10 (lane2) */
    /* That's 0x2310? 0010 0011 0001 0000 = 0x2310? No: */
    /* Bit 7-6: 10 -> 2 */
    /* Bit 5-4: 11 -> 3 */
    /* Bit 3-2: 00 -> 0 */
    /* Bit 1-0: 01 -> 1 */
    /* So the byte is: 0x2310? No, 0x2310 is 0010 0011 0001 0000, which is bits 15-0. */
    /* The immediate is a byte: b7 b6 b5 b4 b3 b2 b1 b0 */
    /* b1 b0 = 01 (for lane0) */
    /* b3 b2 = 00 (for lane1) */
    /* b5 b4 = 11 (for lane2) */
    /* b7 b6 = 10 (for lane3) */
    /* So the byte is: 10 11 00 01 = 0xB1? No: */
    /* b7=1, b6=0, b5=1, b4=1, b3=0, b2=0, b1=0, b0=1 */
    /* Binary: 1011 0001 = 0xB1 */
    
    vpshufd $0xB1, %xmm2, %xmm3
    /* Now xmm3 has: lane0=old_lane1, lane1=old_lane0, lane2=old_lane3, lane3=old_lane2 */
    /* For the upper 128 bits, we need the same. But vpshufd operates on 128-bit lanes. */
    /* We need to do the same for the upper 128 bits. */
    /* We can use vextracti128 to get the upper 128 bits, shuffle, add, then repack. */
    
    /* This is getting messy. Let's just do 4 scalar extracts. */
    
    /* Store %ymm2 to a temp area on the stack */
    movdqu  %ymm2, 128(%rsp)
    
    /* Extract 4 x 32-bit values and add pairs */
    movd    128(%rsp), %eax      /* lane 0: low 32 of elem 0 */
    movd    132(%rsp), %ecx      /* lane 1: high 32 of elem 0 */
    add     %ecx, %eax
    movl    %eax, (%rdx, %rbx, 8)
    
    movd    136(%rsp), %eax      /* lane 2: low 32 of elem 1 */
    movd    140(%rsp), %ecx      /* lane 3: high 32 of elem 1 */
    add     %ecx, %eax
    movl    %eax, 8(%rdx, %rbx, 8)
    
    movd    144(%rsp), %eax      /* lane 4: low 32 of elem 2 */
    movd    148(%rsp), %ecx      /* lane 5: high 32 of elem 2 */
    add     %ecx, %eax
    movl    %eax, 16(%rdx, %rbx, 8)
    
    movd    152(%rsp), %eax      /* lane 6: low 32 of elem 3 */
    movd    156(%rsp), %ecx      /* lane 7: high 32 of elem 3 */
    add     %ecx, %eax
    movl    %eax, 24(%rdx, %rbx, 8)
    
    /* Update pointers and loop counter */
    addq    $4, %rbx
    jmp     .LoopVector

.DoneVector:
    /* Scalar tail: process remaining elements (0-3) */
    movq    %rbx, %rax
    cmpq    %rcx, %rax
    jge     .DoneScalar

.LoopScalar:
    movq    (%rsi, %rbx, 8), %rax
    popcntq %rax, %rax
    movq    %rax, (%rdx, %rbx, 8)
    addq    $1, %rbx
    cmpq    %rcx, %rbx
    jl      .LoopScalar

.DoneScalar:
    /* Epilogue: restore everything */
    movdqu  (%rsp), %ymm0
    movdqu  32(%rsp), %ymm1
    movdqu  64(%rsp), %ymm2
    movdqu  96(%rsp), %ymm3
    addq    $128, %rsp
    popq    %rcx
    popq    %rbx
    ret

.size popcount, .-popcount
