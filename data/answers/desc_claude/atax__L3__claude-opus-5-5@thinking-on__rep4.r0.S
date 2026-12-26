    .text
    .globl  atax
    .type   atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    movq    %rsi, %r10
    andq    $-4, %r10               # r10 = n rounded down to multiple of 4

    # ---- zero y ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11
.Lzero_vec:
    cmpq    %r10, %r11
    jge     .Lzero_tail
    vmovupd %ymm0, (%r8,%r11,8)
    addq    $4, %r11
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rsi, %r11
    jge     .Lrow
    vmovsd  %xmm0, (%r8,%r11,8)
    incq    %r11
    jmp     .Lzero_tail

    # ---- per-row: tmp[i] = A[i,:].x ; y += tmp[i]*A[i,:] ----
.Lrow:
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %r11, %r11
    movq    %rsi, %rax
    andq    $-8, %rax               # rax = n rounded down to multiple of 8
.Ldot8:
    cmpq    %rax, %r11
    jge     .Ldot4
    vmovupd (%rdx,%r11,8), %ymm3
    vmovupd 32(%rdx,%r11,8), %ymm5
    vmulpd  (%rcx,%r11,8), %ymm3, %ymm3
    vmulpd  32(%rcx,%r11,8), %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $8, %r11
    jmp     .Ldot8
.Ldot4:
    cmpq    %r10, %r11
    jge     .Ldot_red
    vmovupd (%rdx,%r11,8), %ymm3
    vmulpd  (%rcx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %r11
.Ldot_red:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
.Ldot_tail:
    cmpq    %rsi, %r11
    jge     .Ldot_done
    vmovsd  (%rdx,%r11,8), %xmm3
    vmulsd  (%rcx,%r11,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %r11
    jmp     .Ldot_tail
.Ldot_done:
    vmovsd  %xmm1, (%r9)
    addq    $8, %r9
    vbroadcastsd %xmm1, %ymm4

    xorq    %r11, %r11
.Laxpy_vec:
    cmpq    %r10, %r11
    jge     .Laxpy_tail
    vmovupd (%rdx,%r11,8), %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  (%r8,%r11,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r11,8)
    addq    $4, %r11
    jmp     .Laxpy_vec
.Laxpy_tail:
    cmpq    %rsi, %r11
    jge     .Lrow_next
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm3
    vaddsd  (%r8,%r11,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r11,8)
    incq    %r11
    jmp     .Laxpy_tail

.Lrow_next:
    leaq    (%rdx,%rsi,8), %rdx
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
