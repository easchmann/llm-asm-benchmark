/* mm2.S — D = beta*D + (alpha*A*B)*C, with tmp as scratch.
   tmp = alpha * A * B   (ni x nk  *  nk x nj  ->  ni x nj)
   D   = beta * D + tmp * C   (ni x nj * nj x nl -> ni x nl)
   All matrices row-major. Uses AVX (256-bit), no AVX-512, no calls. */

    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp

    /* Stack frame (relative to rsp):
       0(%rsp)  : saved tmp pointer
       8(%rsp)  : saved ni
       80(%rsp) : B base   (arg 7)
       88(%rsp) : C base   (arg 8)
       96(%rsp) : D base   (arg 9)                                 */
    mov     %rdi, %r12            /* ni (row counter for both kernels) */
    mov     %rdi, 8(%rsp)         /* save ni for kernel 2 */
    mov     %r8,  (%rsp)          /* save tmp base */
    mov     %rsi, %r13            /* nj */
    mov     %rdx, %r14            /* nk */
    mov     %rcx, %r15            /* nl */
    mov     %r9,  %rbp            /* A base (current row pointer) */
    mov     %r8,  %rbx            /* tmp current row pointer */
    mov     80(%rsp), %r8         /* B base */
    vbroadcastsd %xmm0, %ymm7     /* ymm7 = alpha (broadcast) */

/* ------------------------------------------------------------------
   Kernel 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
   Accumulate row of tmp as sum of scaled B rows, then scale by alpha.
   rbx = current tmp row, rbp = current A row, r8 = B base
   r12 = rows left, r13 = nj, r14 = nk, r11 = k index,
   rax = temp, rdx = B row, rcx = count, rsi = byte offset          */
.Lk1row:
    test    %r12, %r12
    je      .Lk2init

    /* zero current tmp row */
    mov     %r13, %rcx
    vxorps  %ymm3, %ymm3, %ymm3
    xor     %esi, %esi
.Lzero_vec:
    cmp     $4, %rcx
    jb      .Lzero_tail
    vmovupd %ymm3, (%rbx,%rsi)
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lzero_vec
.Lzero_tail:
    test    %rcx, %rcx
    je      .Lzero_done
.Lzero_scal:
    vmovsd  %xmm3, (%rbx,%rsi)
    add     $8, %rsi
    dec     %rcx
    jne     .Lzero_scal
.Lzero_done:

    /* k loop: tmp row += A[i][k] * B[k][*] */
    xor     %r11d, %r11d
.Lk1k:
    cmp     %r14, %r11
    jge     .Lk1scale
    vbroadcastsd (%rbp,%r11,8), %ymm2   /* ymm2 = A[i][k] broadcast */
    mov     %r11, %rax
    imul    %r13, %rax                  /* k * nj */
    lea     (%r8,%rax,8), %rdx          /* B row k */
    mov     %r13, %rcx                  /* nj elements */
    xor     %esi, %esi
.Lk1j_vec:
    cmp     $4, %rcx
    jb      .Lk1j_tail
    vmovupd (%rdx,%rsi), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%rbx,%rsi), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rbx,%rsi)
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lk1j_vec
.Lk1j_tail:
    test    %rcx, %rcx
    je      .Lk1j_done
.Lk1j_scal:
    vmovsd  (%rdx,%rsi), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%rbx,%rsi), %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rsi)
    add     $8, %rsi
    dec     %rcx
    jne     .Lk1j_scal
.Lk1j_done:
    inc     %r11
    jmp     .Lk1k

    /* tmp row *= alpha */
.Lk1scale:
    mov     %r13, %rcx
    xor     %esi, %esi
.Lk1s_vec:
    cmp     $4, %rcx
    jb      .Lk1s_tail
    vmovupd (%rbx,%rsi), %ymm3
    vmulpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rsi)
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lk1s_vec
.Lk1s_tail:
    test    %rcx, %rcx
    je      .Lk1next
.Lk1s_scal:
    vmulsd  (%rbx,%rsi), %xmm0, %xmm3
    vmovsd  %xmm3, (%rbx,%rsi)
    add     $8, %rsi
    dec     %rcx
    jne     .Lk1s_scal
.Lk1next:
    lea     (%rbx,%r13,8), %rbx         /* next tmp row */
    lea     (%rbp,%r14,8), %rbp         /* next A row */
    dec     %r12
    jmp     .Lk1row

/* ------------------------------------------------------------------
   Kernel 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
   Scale D row by beta, then SAXPY-style accumulation over k.
   rdx = current tmp row, rdi = current D row, r9 = C base
   r12 = rows left, r13 = nj (contraction length), r15 = nl,
   r11 = k index, r8 = C row pointer, rcx/rsi = count/offset      */
.Lk2init:
    vbroadcastsd %xmm1, %ymm7     /* ymm7 = beta (broadcast) */
    mov     (%rsp), %rdx          /* tmp row 0 */
    mov     96(%rsp), %rdi        /* D row 0 */
    mov     88(%rsp), %r9         /* C base */
    mov     8(%rsp), %r12         /* ni */
.Lk2row:
    test    %r12, %r12
    je      .Ldone

    /* D row *= beta */
    mov     %r15, %rcx
    xor     %esi, %esi
.Lk2b_vec:
    cmp     $4, %rcx
    jb      .Lk2b_tail
    vmovupd (%rdi,%rsi), %ymm3
    vmulpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi,%rsi)
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lk2b_vec
.Lk2b_tail:
    test    %rcx, %rcx
    je      .Lk2b_done
.Lk2b_scal:
    vmulsd  (%rdi,%rsi), %xmm7, %xmm3
    vmovsd  %xmm3, (%rdi,%rsi)
    add     $8, %rsi
    dec     %rcx
    jne     .Lk2b_scal
.Lk2b_done:

    /* k loop: D row += tmp[i][k] * C[k][:] */
    xor     %r11d, %r11d
.Lk2k:
    cmp     %r13, %r11
    jge     .Lk2next
    vbroadcastsd (%rdx,%r11,8), %ymm2
    mov     %r11, %rax
    imul    %r15, %rax                  /* k * nl */
    lea     (%r9,%rax,8), %r8           /* C row k */
    mov     %r15, %rcx                  /* nl elements */
    xor     %esi, %esi
.Lk2j_vec:
    cmp     $4, %rcx
    jb      .Lk2j_tail
    vmovupd (%r8,%rsi), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rdi,%rsi), %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rsi)
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lk2j_vec
.Lk2j_tail:
    test    %rcx, %rcx
    je      .Lk2j_done
.Lk2j_scal:
    vmulsd  (%r8,%rsi), %xmm2, %xmm3
    vaddsd  (%rdi,%rsi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi,%rsi)
    add     $8, %rsi
    dec     %rcx
    jne     .Lk2j_scal
.Lk2j_done:
    inc     %r11
    jmp     .Lk2k

.Lk2next:
    lea     (%rdx,%r13,8), %rdx         /* next tmp row */
    lea     (%rdi,%r15,8), %rdi         /* next D row */
    dec     %r12
    jmp     .Lk2row

.Ldone:
    vzeroupper
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
