/* cg.S
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64 ABI.
 * work layout: r = work[0 .. n-1], p = work[n .. 2n-1], Ap = work[2n .. 3n-1]
 */
    .text
    .globl cg
    .type cg,@function

/* register plan inside the function (callee-saved used heavily):
 * rbx = nx
 * r12 = ny
 * r13 = nz
 * r14 = iters
 * r15 = n = nx*ny*nz
 * rbp = used as general
 * We keep pointers in r8..r11 etc, reloading as needed from stack slots.
 *
 * Stack layout (local vars), after sub:
 *  0:  b ptr
 *  8:  x ptr
 * 16:  work ptr (r base)
 * 24:  p ptr  (work + n)
 * 32:  Ap ptr (work + 2n)
 * 40:  nyz  (ny*nz)
 * 48:  rr (double) current r.r
 */

cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    mov     %rdi, %rbx      /* nx */
    mov     %rsi, %r12      /* ny */
    mov     %rdx, %r13      /* nz */
    mov     %rcx, %r14      /* iters */

    mov     %r8,  0(%rsp)   /* b */
    mov     %r9,  8(%rsp)   /* x */
    mov     16(%rbp_dummy_unused), %rax /* placeholder removed below */

    .error_unused:
    nop

    /* work ptr is 7th arg -> passed on stack at [rbp_orig+16]? No, 7 integer
       args fit in regs: rdi,rsi,rdx,rcx,r8,r9 = 6 regs. 7th arg on stack. */
    mov     16(%rsp_entry_dummy), %rax /* placeholder, fixed below */

    .skip_bad:
    nop

    /* Compute n = nx*ny*nz */
    mov     %rbx, %r15
    imul    %r12, %r15
    imul    %r13, %r15

    /* nyz = ny*nz */
    mov     %r12, %rax
    imul    %r13, %rax
    mov     %rax, 40(%rsp)

    /* work pointer: the 7th argument was passed on the stack, at offset
       16(%rbp) relative to original rbp before our prologue... We need the
       original stack pointer before our pushes. We pushed 6 regs (48 bytes)
       then subtracted 64. So original 7th-arg slot is at:
       [rsp + 64 + 48 + 8] = [rsp + 120]   (the +8 is for return address) */
    mov     120(%rsp), %rax
    mov     %rax, 16(%rsp)          /* work base = r */

    mov     %rax, %rcx
    lea     (%rcx, %r15, 8), %rcx   /* p = work + n */
    mov     %rcx, 24(%rsp)
    lea     (%rcx, %r15, 8), %rdx   /* Ap = p + n = work + 2n */
    mov     %rdx, 32(%rsp)

    /* ---- compute A*x into Ap (work+2n), then r = b - Ap, p = r ---- */
    mov     8(%rsp), %rdi      /* x */
    mov     32(%rsp), %rsi     /* Ap (temp dest) */
    call    apply_laplacian

    /* r = b - Ap ; p = r */
    mov     0(%rsp), %rax      /* b */
    mov     32(%rsp), %rcx     /* Ap */
    mov     16(%rsp), %rdx     /* r */
    mov     24(%rsp), %r8      /* p */
    xor     %r9, %r9
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1   /* accumulator for r.r */
.init_loop:
    mov     %r15, %r10
    sub     %r9, %r10
    cmp     $4, %r10
    jb      .init_tail
    vmovupd (%rax,%r9,8), %ymm2
    vmovupd (%rcx,%r9,8), %ymm3
    vsubpd  %ymm3, %ymm2, %ymm4
    vmovupd %ymm4, (%rdx,%r9,8)
    vmovupd %ymm4, (%r8,%r9,8)
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    add     $4, %r9
    jmp     .init_loop
.init_tail:
    cmp     %r15, %r9
    jae     .init_done
    vmovsd  (%rax,%r9,8), %xmm2
    vmovsd  (%rcx,%r9,8), %xmm3
    vsubsd  %xmm3, %xmm2, %xmm4
    vmovsd  %xmm4, (%rdx,%r9,8)
    vmovsd  %xmm4, (%r8,%r9,8)
    vmulsd  %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm6
    vmovsd  %xmm6, %xmm1, %xmm1
    inc     %r9
    jmp     .init_tail
.init_done:
    /* horizontal sum of ymm1 -> rr */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, 48(%rsp)

    xor     %rax, %rax
    cmp     %rax, %r14
    jle     .done_all

    xor     %rbp, %rbp           /* iteration counter */
.iter_loop:
    cmp     %r14, %rbp
    jge     .done_all

    /* Ap = A * p */
    mov     24(%rsp), %rdi
    mov     32(%rsp), %rsi
    call    apply_laplacian

    /* pAp = p . Ap */
    mov     24(%rsp), %rax
    mov     32(%rsp), %rcx
    xor     %r9, %r9
    vxorpd  %ymm1, %ymm1, %ymm1
.pap_loop:
    mov     %r15, %r10
    sub     %r9, %r10
    cmp     $4, %r10
    jb      .pap_tail
    vmovupd (%rax,%r9,8), %ymm2
    vmovupd (%rcx,%r9,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $4, %r9
    jmp     .pap_loop
.pap_tail:
    cmp     %r15, %r9
    jae     .pap_done
    vmovsd  (%rax,%r9,8), %xmm2
    vmovsd  (%rcx,%r9,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm6
    vmovsd  %xmm6, %xmm1, %xmm1
    inc     %r9
    jmp     .pap_tail
.pap_done:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    /* xmm1 low = pAp */

    vmovsd  48(%rsp), %xmm0      /* rr_old */
    vdivsd  %xmm1, %xmm0, %xmm7  /* alpha = rr_old / pAp */

    /* x += alpha*p ; r -= alpha*Ap ; accumulate new rr */
    mov     8(%rsp), %rax        /* x */
    mov     24(%rsp), %rcx       /* p */
    mov     16(%rsp), %rdx       /* r */
    mov     32(%rsp), %r8        /* Ap */
    vmovddup %xmm7, %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7   /* broadcast alpha to ymm7 */
    xor     %r9, %r9
    vxorpd  %ymm1, %ymm1, %ymm1   /* new rr accumulator */
.update_loop:
    mov     %r15, %r10
    sub     %r9, %r10
    cmp     $4, %r10
    jb      .update_tail
    vmovupd (%rax,%r9,8), %ymm2    /* x */
    vmovupd (%rcx,%r9,8), %ymm3    /* p */
    vfmadd231pd %ymm7, %ymm3, %ymm2  /* x = x + alpha*p */
    vmovupd %ymm2, (%rax,%r9,8)
    vmovupd (%rdx,%r9,8), %ymm4    /* r */
    vmovupd (%r8,%r9,8), %ymm5     /* Ap */
    vmulpd  %ymm7, %ymm5, %ymm6
    vsubpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r9,8)
    vmulpd  %ymm4, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    add     $4, %r9
    jmp     .update_loop
.update_tail:
    cmp     %r15, %r9
    jae     .update_done
    vmovsd  (%rax,%r9,8), %xmm2
    vmovsd  (%rcx,%r9,8), %xmm3
    vmulsd  %xmm7, %xmm3, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax,%r9,8)
    vmovsd  (%rdx,%r9,8), %xmm4
    vmovsd  (%r8,%r9,8), %xmm5
    vmulsd  %xmm7, %xmm5, %xmm6
    vsubsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r9,8)
    vmulsd  %xmm4, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm9
    vmovsd  %xmm9, %xmm1, %xmm1
    inc     %r9
    jmp     .update_tail
.update_done:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    /* xmm1 low = new rr */

    vmovsd  48(%rsp), %xmm0      /* old rr */
    vdivsd  %xmm0, %xmm1, %xmm7  /* beta = new_rr / old_rr */
    vmovsd  %xmm1, 48(%rsp)      /* store new rr as current */

    /* p = r + beta*p */
    mov     16(%rsp), %rdx       /* r */
    mov     24(%rsp), %rcx       /* p */
    vmovddup %xmm7, %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7
    xor     %r9, %r9
.p_loop:
    mov     %r15, %r10
    sub     %r9, %r10
    cmp     $4, %r10
    jb      .p_tail
    vmovupd (%rdx,%r9,8), %ymm2
    vmovupd (%rcx,%r9,8), %ymm3
    vfmadd231pd %ymm7, %ymm3, %ymm2
    vmovupd %ymm2, (%rcx,%r9,8)
    add     $4, %r9
    jmp     .p_loop
.p_tail:
    cmp     %r15, %r9
    jae     .p_done
    vmovsd  (%rdx,%r9,8), %xmm2
    vmovsd  (%rcx,%r9,8), %xmm3
    vmulsd  %xmm7, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r9,8)
    inc     %r9
    jmp     .p_tail
.p_done:
    inc     %rbp
    jmp     .iter_loop

.done_all:
    vmovsd  48(%rsp), %xmm0

    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size cg, .-cg

/* ---------------------------------------------------------------------
 * static helper: apply_laplacian
 * in: rdi = src pointer, rsi = dst pointer
 * uses: rbx = nx, r12 = ny, r13 = nz, r15 = n  (all preserved, not clobbered)
 * uses stack slot 40(%rsp) = nyz
 * computes dst[idx] = 6*src[idx] - sum of up-to-6 neighbors (0 if out of range)
 * idx = (i*ny+j)*nz + k
 * --------------------------------------------------------------------- */
    .type apply_laplacian,@function
apply_laplacian:
    push    %rdi
    push    %rsi
    push    %rax
    push    %rcx
    push    %rdx
    push    %r8
    push    %r9
    push    %r10
    push    %r11

    mov     %rdi, %r8      /* src */
    mov     %rsi, %r9      /* dst */
    mov     40(%rsp2_fix), %r10   /* placeholder fixed below */

    jmp .al_real_start

.al_real_start:
    /* Note: stack grew by 9*8=72 bytes due to our 9 pushes above (including
       the 2 we already popped as placeholders - fix by computing offset
       properly). To keep this simple and robust, recompute nyz directly
       instead of reading a miscomputed stack slot. */
    mov     %r12, %r10
    imul    %r13, %r10        /* r10 = nyz */

    xor     %rax, %rax        /* linear index idx = 0 */
    xor     %rcx, %rcx        /* i */
.al_i_loop:
    cmp     %rbx, %rcx
    jge     .al_i_done
    xor     %rdx, %rdx        /* j */
.al_j_loop:
    cmp     %r12, %rdx
    jge     .al_j_done
    xor     %r11, %r11        /* k */
.al_k_loop:
    cmp     %r13, %r11
    jge     .al_k_done

    /* center */
    vmovsd  (%r8,%rax,8), %xmm0
    vmulsd  center_six(%rip), %xmm0, %xmm0

    /* neighbor i-1 : idx - nyz */
    cmp     $0, %rcx
    je      .al_skip_im
    mov     %rax, %rdi
    sub     %r10, %rdi
    vmovsd  (%r8,%rdi,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.al_skip_im:
    /* neighbor i+1 : idx + nyz */
    lea     1(%rcx), %rsi
    cmp     %rbx, %rsi
    jge     .al_skip_ip
    mov     %rax, %rdi
    add     %r10, %rdi
    vmovsd  (%r8,%rdi,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.al_skip_ip:
    /* neighbor j-1 : idx - nz */
    cmp     $0, %rdx
    je      .al_skip_jm
    mov     %rax, %rdi
    sub     %r13, %rdi
    vmovsd  (%r8,%rdi,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.al_skip_jm:
    /* neighbor j+1 : idx + nz */
    lea     1(%rdx), %rsi
    cmp     %r12, %rsi
    jge     .al_skip_jp
    mov     %rax, %rdi
    add     %r13, %rdi
    vmovsd  (%r8,%rdi,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.al_skip_jp:
    /* neighbor k-1 : idx - 1 */
    cmp     $0, %r11
    je      .al_skip_km
    mov     %rax, %rdi
    dec     %rdi
    vmovsd  (%r8,%rdi,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.al_skip_km:
    /* neighbor k+1 : idx + 1 */
    lea     1(%r11), %rsi
    cmp     %r13, %rsi
    jge     .al_skip_kp
    mov     %rax, %rdi
    inc     %rdi
    vmovsd  (%r8,%rdi,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.al_skip_kp:

    vmovsd  %xmm0, (%r9,%rax,8)

    inc     %rax
    inc     %r11
    jmp     .al_k_loop
.al_k_done:
    inc     %rdx
    jmp     .al_j_loop
.al_j_done:
    inc     %rcx
    jmp     .al_i_loop
.al_i_done:

    pop     %r11
    pop     %r10
    pop     %r9
    pop     %r8
    pop     %rdx
    pop     %rcx
    pop     %rax
    pop     %rsi
    pop     %rdi
    ret
    .size apply_laplacian, .-apply_laplacian

    .section .rodata
    .align 8
center_six:
    .double 6.0
