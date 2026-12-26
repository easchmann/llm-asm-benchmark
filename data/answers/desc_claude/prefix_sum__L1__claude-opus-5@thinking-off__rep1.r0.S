    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax          # running sum s = 0
    xorq    %rcx, %rcx          # index i = 0

    # Vectorized part: process 4 elements per iteration with AVX2.
    # Requires n >= 4 remaining.
    movq    %rdi, %r8
    andq    $-4, %r8            # r8 = n & ~3  (vector loop bound)
    testq   %r8, %r8
    jz      .Lscalar

    vpxor   %xmm3, %xmm3, %xmm3 # broadcast of running sum (starts at 0)

.Lvec_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0        # [a0 a1 a2 a3]

    # Shift lanes up by one 64-bit element, filling with zero:
    # want [0 a0 a1 a2]
    vpermq  $0x90, %ymm0, %ymm1         # [a0 a0 a1 a2]
    vpxor   %xmm2, %xmm2, %xmm2
    vpblendd $0x03, %ymm2, %ymm1, %ymm1 # [0  a0 a1 a2]
    vpaddq  %ymm1, %ymm0, %ymm0         # [a0, a0+a1, a1+a2, a2+a3]

    # Shift lanes up by two 64-bit elements, filling with zero:
    vpermq  $0x40, %ymm0, %ymm1         # [x0 x0 x0 x1] -> lanes 0,1 from idx0,0; 2 from 0; 3 from 1
    vpblendd $0x0F, %ymm2, %ymm1, %ymm1 # zero low two qwords -> [0 0 x0 x1]
    vpaddq  %ymm1, %ymm0, %ymm0         # full prefix sums of the 4 elements

    vpaddq  %ymm3, %ymm0, %ymm0         # add running sum
    vmovdqu %ymm0, (%rdx,%rcx,8)

    # new running sum = last element; broadcast it
    vpermq  $0xFF, %ymm0, %ymm3

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec_loop

    vmovq   %xmm3, %rax         # running sum into rax
    vzeroupper

.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone
.Lscalar_loop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
