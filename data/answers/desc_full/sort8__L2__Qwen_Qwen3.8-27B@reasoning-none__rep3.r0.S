    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# System V calling convention:
#   rdi = n
#   rsi = a

sort8:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12     # r12 = n
    movq    %rsi, %r13     # r13 = a

    # Number of 8-element blocks
    # n is a multiple of 8, so n/8 is number of blocks
    shrq    %r12, 3        # r12 = n/8

    # Loop over each block
    # r13 = a + block_index * 8
    # We'll use r14 as block index counter

    xorq    %r14, %r14     # r14 = 0 (block index)

.block_loop:
    cmpq    %r14, %r12
    je      .done

    # Load 8 longs from a + r14*8
    # Use SSE/AVX to load 8 64-bit values (512 bits)
    # Or load 4 at a time with SSE2

    # Point to current block
    leaq    (%r13, %r14, 8), %r15   # r15 = a + r14*8

    # Load 8 64-bit integers
    # Use ymm registers (AVX) to load 8 64-bit values
    vmovdqa %ymm0, (%r15)           # ymm0 = first 4 longs? No, ymm is 32 bytes = 4 longs
    # Actually ymm is 256 bits = 4 x 64-bit. We need 8 longs = 64 bytes.
    # So we need two ymm registers or use zmm (but no AVX-512).
    # Let's use two ymm registers or four xmm registers.

    # Let me reload: 8 longs = 64 bytes = 512 bits
    # We can use two ymm registers (each 256 bits = 4 longs)
    # Or we can just work with individual 64-bit values.

    # Let's use a simpler approach: load into registers and do insertion sort or other.
    # Actually, let's load 8 values and perform a sorting network or use a simple sort.

    # Let me use a different approach: load 8 values, do a simple sort (like selection sort 
    # with 7*6/2 = 21 comparisons, but with SIMD we can do better).

    # Actually, the simplest correct approach for 8 elements: use a sorting network.
    # But let's just do a simple sort using comparisons and moves.

    # Load 8 values into registers
    movq    (%r15), %rax       # rax = a[0]
    movq    8(%r15), %rcx     # rcx = a[1]
    movq    16(%r15), %rdx    # rdx = a[2]
    movq    24(%r15), %rbx    # rbx = a[3]
    movq    32(%r15), %r8     # r8 = a[4]
    movq    40(%r15), %r9     # r9 = a[5]
    movq    48(%r15), %r10    # r10 = a[6]
    movq    56(%r15), %r11    # r11 = a[7]

    # Now sort these 8 values in registers.
    # We can use a sorting network for 8 elements.
    # A standard 8-input sorting network has 19 comparators.
    # But implementing that in assembly with conditional moves is feasible.

    # Alternatively, do a simple insertion sort or use bitonic sort network.

    # Let me use a bitonic sorting network for 8 elements.
    # Actually, let me just do a simple selection sort - it's 21 comparisons max.
    # But that's a lot of code. Let me use a known 8-element sorting network.

    # Here's an 8-element sorting network (comparators (i,j) mean compare-swap a[i] and a[j]):
    # Layer 1: (0,1), (2,3), (4,5), (6,7)
    # Layer 2: (0,2), (1,3), (4,6), (5,7)
    # Layer 3: (0,4), (1,5), (2,6), (3,7)
    # Layer 4: (1,2), (3,4), (5,6)
    # Layer 5: (0,1), (2,3), (4,5), (6,7)

    # Wait, that's not quite right. Let me use a proper 8-sorting network.

    # Actually, a simpler approach: use the following network which is known to work:
    # (0,4),(1,5),(2,6),(3,7)
    # (0,2),(1,3),(4,6),(5,7)
    # (0,1),(2,3),(4,5),(6,7)
    # (2,4),(3,5)
    # (1,3),(4,6)
    # (2,4)

    # Hmm, I'm not sure of the exact minimal network. Let me just do a simple insertion sort
    # in the 8 registers. It will be slow but correct.

    # Actually, let me just do a straightforward insertion sort on the 8 values.
    # For i = 1 to 7, insert a[i] into sorted position in a[0..i-1]

    # Insertion sort:
    # i=1: compare rcx with rax, swap if needed
    cmpq    %rax, %rcx
    jge     .i1_ok
    xchgq   %rax, %rcx
.i1_ok:

    # i=2: insert rdx into a[0..1]
    cmpq    %rcx, %rdx
    jge     .i2_ok
    xchgq   %rcx, %rdx
.i2_ok:
    cmpq    %rax, %rcx
    jge     .i2_ok2
    xchgq   %rax, %rcx
.i2_ok2:

    # i=3: insert rbx into a[0..2]
    cmpq    %rdx, %rbx
    jge     .i3_ok
    xchgq   %rdx, %rbx
.i3_ok:
    cmpq    %rcx, %rdx
    jge     .i3_ok2
    xchgq   %rcx, %rdx
.i3_ok2:
    cmpq    %rax, %rcx
    jge     .i3_ok3
    xchgq   %rax, %rcx
.i3_ok3:

    # i=4: insert r8 into a[0..3]
    cmpq    %rbx, %r8
    jge     .i4_ok
    xchgq   %rbx, %r8
.i4_ok:
    cmpq    %rdx, %rbx
    jge     .i4_ok2
    xchgq   %rdx, %rbx
.i4_ok2:
    cmpq    %rcx, %rdx
    jge     .i4_ok3
    xchgq   %rcx, %rdx
.i4_ok3:
    cmpq    %rax, %rcx
    jge     .i4_ok4
    xchgq   %rax, %rcx
.i4_ok4:

    # i=5: insert r9 into a[0..4]
    cmpq    %r8, %r9
    jge     .i5_ok
    xchgq   %r8, %r9
.i5_ok:
    cmpq    %rbx, %r8
    jge     .i5_ok2
    xchgq   %rbx, %r8
.i5_ok2:
    cmpq    %rdx, %rbx
    jge     .i5_ok3
    xchgq   %rdx, %rbx
.i5_ok3:
    cmpq    %rcx, %rdx
    jge     .i5_ok4
    xchgq   %rcx, %rdx
.i5_ok4:
    cmpq    %rax, %rcx
    jge     .i5_ok5
    xchgq   %rax, %rcx
.i5_ok5:

    # i=6: insert r10 into a[0..5]
    cmpq    %r9, %r10
    jge     .i6_ok
    xchgq   %r9, %r10
.i6_ok:
    cmpq    %r8, %r9
    jge     .i6_ok2
    xchgq   %r8, %r9
.i6_ok2:
    cmpq    %rbx, %r8
    jge     .i6_ok3
    xchgq   %rbx, %r8
.i6_ok3:
    cmpq    %rdx, %rbx
    jge     .i6_ok4
    xchgq   %rdx, %rbx
.i6_ok4:
    cmpq    %rcx, %rdx
    jge     .i6_ok5
    xchgq   %rcx, %rdx
.i6_ok5:
    cmpq    %rax, %rcx
    jge     .i6_ok6
    xchgq   %rax, %rcx
.i6_ok6:

    # i=7: insert r11 into a[0..6]
    cmpq    %r10, %r11
    jge     .i7_ok
    xchgq   %r10, %r11
.i7_ok:
    cmpq    %r9, %r10
    jge     .i7_ok2
    xchgq   %r9, %r10
.i7_ok2:
    cmpq    %r8, %r9
    jge     .i7_ok3
    xchgq   %r8, %r9
.i7_ok3:
    cmpq    %rbx, %r8
    jge     .i7_ok4
    xchgq   %rbx, %r8
.i7_ok4:
    cmpq    %rdx, %rbx
    jge     .i7_ok5
    xchgq   %rdx, %rbx
.i7_ok5:
    cmpq    %rcx, %rdx
    jge     .i7_ok6
    xchgq   %rcx, %rdx
.i7_ok6:
    cmpq    %rax, %rcx
    jge     .i7_ok7
    xchgq   %rax, %rcx
.i7_ok7:

    # Store back
    movq    %rax, (%r15)
    movq    %rcx, 8(%r15)
    movq    %rdx, 16(%r15)
    movq    %rbx, 24(%r15)
    movq    %r8, 32(%r15)
    movq    %r9, 40(%r15)
    movq    %r10, 48(%r15)
    movq    %r11, 56(%r15)

    incq    %r14
    jmp     .block_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
