#include <immintrin.h>

.text
.global bicg
.type bicg, @function
bicg:
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double*)
    # rcx = s (double*)
    # r8  = q (double*)
    # r9  = p (const double*)
    # [rsp+8] = r (const double*)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = s
    movq    %r8,  %r14        # r14 = q
    movq    %r9,  %r15        # r15 = p
    movq    16(%rbp), %rsi    # rsi = r (from stack)

    # Zero initialize s (size m) and q (size n)
    # s = r13, len = r10
    # q = r14, len = r11

    # Clear s
    xorq    %rax, %rax
    movq    %r10, %rcx
    testq   %rcx, %rcx
    jz      2f
    pxor    %xmm0, %xmm0
1:  cmpq    $4, %rcx
    jb      3f
    movups  %xmm0, (%r13)
    addq    $32, %r13
    subq    $4, %rcx
    jmp     1b
3:  testq   %rcx, %rcx
    jz      2f
    movq    $0, (%r13)
    addq    $8, %r13
    decq    %rcx
    jmp     3b
2:

    # Clear q
    movq    %r14, %rdi
    movq    %r11, %rcx
    testq   %rcx, %rcx
    jz      5f
    pxor    %xmm0, %xmm0
4:  cmpq    $4, %rcx
    jb      6f
    movups  %xmm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     4b
6:  testq   %rcx, %rcx
    jz      5f
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jmp     6b
5:

    # Compute q = A * p
    # A (r12) is n x m row-major. p (r15) len m. q (r14) len n.
    # Loop over rows i=0..n-1
    movq    %r11, %rcx        # rcx = n
    testq   %rcx, %rcx
    jz      compute_s_loop
    movq    %r14, %rdi        # rdi = q (output pointer)
    movq    %r12, %rsi        # rsi = A (current row pointer)
    movq    %r10, %rbx        # rbx = m

compute_q_outer:
    # Compute dot product of row rsi (len m) with p (r15)
    # Result stored to rdi
    pxor    %xmm0, %xmm0      # sum1
    pxor    %xmm1, %xmm1      # sum2
    pxor    %xmm2, %xmm2      # sum3
    pxor    %xmm3, %xmm3      # sum4
    movq    %rbx, %rax        # rax = m
    movq    %rsi, %r8         # r8 = row pointer
    movq    %r15, %r9         # r9 = p pointer

    testq   %rax, %rax
    jz      q_horizontal_add

    # Vectorized loop (4 doubles per iteration = 256-bit)
    # Process 4 elements at a time using YMM registers
    cmpq    $4, %rax
    jb      q_scalar_loop

q_vector_loop:
    vmovupd (%r8), %ymm4       # Load 4 elements from A row
    vmovupd (%r9), %ymm5       # Load 4 elements from p
    vmulpd  %ymm5, %ymm4, %ymm4 # Multiply
    vaddpd  %ymm4, %xmm0, %xmm0 # Add to sum (low 128 of ymm0)
    vextractf128 $1, %ymm4, %xmm4 # Extract high 128
    vaddpd  %xmm4, %xmm1, %xmm1 # Add to sum1
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rax
    cmpq    $4, %rax
    jae     q_vector_loop

    # Handle remainder with XMM (2 doubles)
    testq   %rax, %rax
    jz      q_horizontal_add
    cmpq    $2, %rax
    jb      q_scalar_1
    vmovupd (%r8), %xmm4
    vmovupd (%r9), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    addq    $16, %r8
    addq    $16, %r9
    subq    $2, %rax

q_scalar_1:
    testq   %rax, %rax
    jz      q_horizontal_add
    movsd   (%r8), %xmm4
    mulsd   (%r9), %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    jmp     q_horizontal_add

q_scalar_loop:
    # Scalar fallback for m < 4
    pxor    %xmm0, %xmm0
    pxor    %xmm1, %xmm1
1:  movsd   (%r8), %xmm4
    mulsd   (%r9), %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     1b
    jmp     q_store

q_horizontal_add:
    # xmm0 holds sum of elements 0,4,8... and 2,6,10... (low 128 of ymm accumulators)
    # xmm1 holds sum of elements 1,5,9... and 3,7,11... (high 128 of ymm accumulators)
    # Reduce xmm0 and xmm1 to scalar
    vhaddpd %xmm1, %xmm0, %xmm0  # xmm0[0]=xmm0[0]+xmm0[1], xmm0[1]=xmm1[0]+xmm1[1]
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0[0] = total sum

q_store:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    addq    %rbx, %rsi        # rsi += m * 8 (next row) -> wait, rsi is byte pointer. m is element count.
    # rsi = A + i * m * 8. Next row: rsi + m * 8.
    leaq    (%rsi, %rbx, 8), %rsi
    decq    %rcx
    jnz     compute_q_outer

compute_s_loop:
    # Compute s = A^T * r
    # A (r12) n x m row-major. r (rsi) len n. s (r13) len m.
    # s[j] = sum_i A[i*m + j] * r[i]
    # Loop over columns j=0..m-1
    movq    %r10, %rcx        # rcx = m
    testq   %rcx, %rcx
    jz      done
    movq    %r13, %rdi        # rdi = s (output pointer)
    movq    %r12, %r8         # r8 = A base

s_outer_loop:
    # Compute dot product of column j with r
    # Column j elements: A[i*m + j] for i=0..n-1. Stride = m*8 bytes.
    pxor    %xmm0, %xmm0
    pxor    %xmm1, %xmm1
    pxor    %xmm2, %xmm2
    pxor    %xmm3, %xmm3
    movq    %r11, %rax        # rax = n
    movq    %r8, %r9          # r9 = A column pointer (starts at A + j)
    movq    %rsi, %r10        # r10 = r pointer

    testq   %rax, %rax
    jz      s_horizontal_add

    # Vectorization for strided access is hard. Use scalar with unrolling or software pipelining.
    # Since stride is m*8, we cannot use contiguous loads easily unless m is small.
    # We will use scalar loop with 4x unrolling.
    movq    %rbx, %r11        # r11 = stride_m8 = m*8
    shlq    $3, %r11          # r11 = m * 8 (byte stride)

s_scalar_loop:
    cmpq    $4, %rax
    jb      s_scalar_remainder

    # Unroll 4
    movsd   (%r9), %xmm4
    mulsd   (%r10), %xmm4
    addsd   %xmm4, %xmm0
    addq    %r11, %r9
    addq    $8, %r10

    movsd   (%r9), %xmm4
    mulsd   (%r10), %xmm4
    addsd   %xmm4, %xmm1
    addq    %r11, %r9
    addq    $8, %r10

    movsd   (%r9), %xmm4
    mulsd   (%r10), %xmm4
    addsd   %xmm4, %xmm2
    addq    %r11, %r9
    addq    $8, %r10

    movsd   (%r9), %xmm4
    mulsd   (%r10), %xmm4
    addsd   %xmm4, %xmm3
    addq    %r11, %r9
    addq    $8, %r10

    subq    $4, %rax
    jmp     s_scalar_loop

s_scalar_remainder:
    testq   %rax, %rax
    jz      s_reduce
    movsd   (%r9), %xmm4
    mulsd   (%r10), %xmm4
    addsd   %xmm4, %xmm0
    addq    %r11, %r9
    addq    $8, %r10
    decq    %rax
    jnz     s_scalar_remainder

s_reduce:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0

s_store:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    addq    $8, %r8           # Next column base: A + (j+1)
    decq    %rcx
    jnz     s_outer_loop

done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
