    .text
    .globl atax
    .type atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    pushq   %rbx

    movq    %rsi, %r10
    andq    $-4, %r10              # r10 = n rounded down to multiple of 4
    leaq    (,%rsi,8), %rbx        # row stride in bytes

    # ---- zero y ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lz_vec:
    cmpq    %r10, %rax
    jge     .Lz_tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lz_vec
.Lz_tail:
    cmpq    %rsi, %rax
    jge     .Lz_done
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lz_tail
.Lz_done:

    xorl    %r11d, %r11d           # i = 0
.Lrow:
    # ---- t = dot(A[i,:], x) ----
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax
.Ld_vec:
    cmpq    %r10, %rax
    jge     .Ld_red
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Ld_vec
.Ld_red:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
.Ld_tail:
    cmpq    %rsi, %rax
    jge     .Ld_done
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rax
    jmp     .Ld_tail
.Ld_done:
    vmovsd  %xmm1, (%r9,%r11,8)    # tmp[i] = t

    # ---- y += t * A[i,:] ----
    vbroadcastsd %xmm1, %ymm1
    xorl    %eax, %eax
.La_vec:
    cmpq    %r10, %rax
    jge     .La_tail
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm3
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .La_vec
.La_tail:
    cmpq    %rsi, %rax
    jge     .La_done
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm3
    vaddsd  (%r8,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    incq    %rax
    jmp     .La_tail
.La_done:

    addq    %rbx, %rdx             # next row
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
