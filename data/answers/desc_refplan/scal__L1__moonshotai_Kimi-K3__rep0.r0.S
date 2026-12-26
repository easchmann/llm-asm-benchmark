    .text
    .globl  scal
    .type   scal, @function
# void scal(long n /* rdi */, double a /* xmm0 */, double *x /* rsi */)
scal:
    vbroadcastsd %xmm0, %ymm0       # ymm0 = (a, a, a, a); xmm0 keeps a for the tail
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & -4: end index of the 4-wide part
    xorl    %ecx, %ecx              # i = 0
    cmpq    %rax, %rcx
    jge     .Ltail_setup            # fewer than 4 elements: skip vector loop

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1     # multiply all four lanes by a
    vmovupd %ymm1, (%rsi,%rcx,8)    # store x[i..i+3]
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvec_loop

.Ltail_setup:
    cmpq    %rdi, %rcx
    jge     .Ldone                  # n was a multiple of 4

.Ltail_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1    # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1     # x[i] * a
    vmovsd  %xmm1, (%rsi,%rcx,8)    # store x[i]
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Ltail_loop

.Ldone:
    vzeroupper                      # avoid AVX/SSE transition penalties
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
