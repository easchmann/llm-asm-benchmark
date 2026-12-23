# scal: void scal(long n, double a, double *x)
#       x[i] = a * x[i]  for i = 0..n-1
#       System V AMD64 ABI
#       Arguments: rdi = n, xmm0 = a, rsi = x
#       Uses SSE2/AVX. No external calls.

    .text
    .globl scal
    .type scal, @function
scal:
    # Check for small n or alignment issues
    cmp     $4, %rdi
    jl      .Lscalar_loop

    # Vectorized path: process 4 doubles at a time using SSE2
    mov     %rdi, %rcx
    shr     $2, %rcx                # number of 4-element groups
    test    %rcx, %rcx
    jz      .Lscalar_loop

    # Broadcast scalar 'a' to both lanes of xmm1
    movsd   %xmm0, %xmm1
    unpcklpd %xmm0, %xmm1           # xmm1 = [a, a] (two doubles)

    .align 16
.Lvector_loop:
    movupd  (%rsi), %xmm2           # xmm2 = x[0..1]
    movupd  16(%rsi), %xmm3         # xmm3 = x[2..3]
    mulpd   %xmm1, %xmm2
    mulpd   %xmm1, %xmm3
    movupd  %xmm2, (%rsi)
    movupd  %xmm3, 16(%rsi)
    add     $32, %rsi
    dec     %rcx
    jnz     .Lvector_loop

    # Remaining elements (0..3)
    and     $3, %rdi
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    add     $8, %rsi
    dec     %rdi
    jnz     .Lscalar_loop

.Ldone:
    ret
    .size scal, .-scal
