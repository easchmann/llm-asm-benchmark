.text
.globl scal
scal:
    # System V calling convention:
    #   rdi  = n (long)
    #   xmm0 = a (double)
    #   rsi  = x (double *)

    testq   %rdi, %rdi
    jle     .Ldone

    # Broadcast scalar a into all 4 lanes of a YMM register
    vbroadcastsd %xmm0, %ymm1

    # rax = number of 4-element chunks
    movq    %rdi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lsmall_n

    # ---- Main AVX loop: 4 doubles per iteration ----
    leaq    0(%rsi), %rdx
.Lbody:
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    decq    %rax
    jnz     .Lbody

    # ---- Tail after main loop: 0..3 elements remain ----
    movq    %rdi, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Ldone

    # If >= 2 remaining, process a pair with XMM
    cmpq    $2, %rcx
    jl      .Ltail_one
    vmovlpd (%rdx), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    vmovlpd %xmm2, (%rdx)
    addq    $16, %rdx
    subq    $2, %rcx
.Ltail_one:
    testq   %rcx, %rcx
    jz      .Ldone
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    jmp     .Ldone

    # ---- Small-n path (n < 4) ----
.Lsmall_n:
    leaq    0(%rsi), %rdx
    movq    %rdi, %rcx
.Lsmall_loop:
    cmpq    $2, %rcx
    jl      .Lsmall_one
    vmovlpd (%rdx), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    vmovlpd %xmm2, (%rdx)
    addq    $16, %rdx
    subq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Ldone
    jmp     .Lsmall_loop
.Lsmall_one:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    jmp     .Ldone

.Ldone:
    ret
