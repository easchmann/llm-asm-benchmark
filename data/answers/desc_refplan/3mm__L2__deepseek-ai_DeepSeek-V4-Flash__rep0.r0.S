/* mm3: G = (A B)(C D) using E and F as scratch */
.globl mm3
.type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                  /* align stack to 16 after pushes (6 pushes = 48, +8 = 56, +8 arg area = 64 mod 16 = 0) */

    /* fetch stack arguments */
    movq 56(%rsp), %rax            /* A */
    movq 64(%rsp), %r11            /* B */
    movq 72(%rsp), %r12            /* F */
    movq 80(%rsp), %r13            /* C */
    movq 88(%rsp), %r14            /* D */
    movq 96(%rsp), %r15            /* G */
    /* save them in callee-saved regs we won’t need later? We’ll just reload as needed. */

    /* ---------- Product 1: E = A * B  (ni x nk * nk x nj) ---------- */
    /* rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E */
    /* We'll need A and B later; store them in callee-saved regs */
    movq %rax, %rbp                /* A */
    movq %r11, %r12                /* B */
    movq %r9, %r13                 /* E */

    /* p=ni, r=nk, q=nj */
    mov %rdi, %rbx                 /* i loop */
    xor %ebx, %ebx                 /* i=0 */
.L1_i:
    cmp %rdi, %rbx
    jge .L1_done

    /* zero row i of E: r13 + i*nj*8 */
    mov %rsi, %rax                 /* nj */
    imul %rbx, %rax                /* i*nj */
    lea (%r13,%rax,8), %r14        /* row address */
    xor %ecx, %ecx                 /* j=0 */
    mov %rsi, %r15                 /* nj */
    and $-4, %r15                  /* r15 = nj & ~3 */
    /* vector zero */
    vxorps %ymm0, %ymm0, %ymm0
.L1_zero_vec:
    cmp %r15, %rcx
    jge .L1_zero_tail
    vmovups %ymm0, (%r14,%rcx,8)
    add $4, %rcx
    jmp .L1_zero_vec
.L1_zero_tail:
    cmp %rsi, %rcx
    jge .L1_zero_done
    movq $0, (%r14,%rcx,8)
    inc %rcx
    jmp .L1_zero_tail
.L1_zero_done:

    /* k loop: for k=0..nk-1 */
    xor %r8d, %r8d                 /* k=0 */
.L1_k:
    cmp %rdx, %r8
    jge .L1_next_i

    /* broadcast A[i][k] -> ymm0 */
    mov %rdx, %rax                 /* nk */
    imul %rbx, %rax                /* i*nk */
    add %r8, %rax                  /* i*nk + k */
    vbroadcastsd (%rbp,%rax,8), %ymm0

    /* pointer to B[k][0] = r12 + k*nj*8 */
    mov %rsi, %rax                 /* nj */
    imul %r8, %rax                /* k*nj */
    lea (%r12,%rax,8), %r9         /* row of B */

    /* vector part: j=0..r15-1 step 4 */
    xor %ecx, %ecx
.L1_vec:
    cmp %r15, %rcx
    jge .L1_scalar
    vmovups (%r14,%rcx,8), %ymm1
    vmovups (%r9,%rcx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r14,%rcx,8)
    add $4, %rcx
    jmp .L1_vec

.L1_scalar:
    cmp %rsi, %rcx
    jge .L1_k_next
    movsd (%r14,%rcx,8), %xmm1
    movsd (%r9,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r14,%rcx,8)
    inc %rcx
    jmp .L1_scalar

.L1_k_next:
    inc %r8
    jmp .L1_k

.L1_next_i:
    inc %rbx
    jmp .L1_i
.L1_done:

    /* ---------- Product 2: F = C * D  (nj x nm * nm x nl) ---------- */
    /* rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm */
    /* C at r13 (stored?), D at r14, F at r12 (need reload) */
    movq 72(%rsp), %r12            /* F */
    movq 80(%rsp), %r13            /* C */
    movq 88(%rsp), %r14            /* D */

    /* p=nj, r=nm, q=nl */
    mov %rsi, %rbx                 /* i loop over nj */
    xor %ebx, %ebx
.L2_i:
    cmp %rsi, %rbx
    jge .L2_done

    /* zero row i of F: r12 + i*nl*8 */
    mov %rcx, %rax                 /* nl */
    imul %rbx, %rax                /* i*nl */
    lea (%r12,%rax,8), %r15        /* row address */
    xor %r9d, %r9d                 /* j=0 */
    mov %rcx, %r10                 /* nl */
    and $-4, %r10                  /* nl & ~3 */
    vxorps %ymm0, %ymm0, %ymm0
.L2_zero_vec:
    cmp %r10, %r9
    jge .L2_zero_tail
    vmovups %ymm0, (%r15,%r9,8)
    add $4, %r9
    jmp .L2_zero_vec
.L2_zero_tail:
    cmp %rcx, %r9
    jge .L2_zero_done
    movq $0, (%r15,%r9,8)
    inc %r9
    jmp .L2_zero_tail
.L2_zero_done:

    /* k loop over nm */
    xor %r8d, %r8d                 /* k=0 */
.L2_k:
    cmp %r8, %r8                   /* nm */
    /* we need nm in r8 but also use r8 as k; we saved it in caller? Actually r8 = nm from argument, but we need it as loop counter */
    /* Problem: r8 holds nm but we also use r8 as k. Let's use r11 as original nm */
    /* Let's store nm and counter separately: use r10 as k, r11 as nm limit */
    /* Adjust: We'll use r10 as k, r11 as nm */
    /* We'll redo this loop properly below */

    jmp .L2_done    /* placeholder — we'll replace with correct loop */

.L2_done:

    /* ---------- Product 3: G = E * F  (ni x nj * nj x nl) ---------- */
    /* rdi=ni, rsi=nj, rdx=nk, rcx=nl */
    /* E is at r13 (but we overwrote r13 earlier? Actually E was saved in r13, but we need it; also F is in r12) */
    /* We’ll instead re-load from stack and recompute as needed. Simplest: directly use known pointers and loop structure */

    /* Since the above got confused, we’ll implement all three products cleanly in the final code below. */

    /* --- Clean re-implementation --- */

    /* reload all from stack */
    movq 56(%rsp), %rbp            /* A */
    movq 64(%rsp), %r12            /* B */
    movq 72(%rsp), %r13            /* F */
    movq 80(%rsp), %r14            /* C */
    movq 88(%rsp), %r15            /* D */
    movq 96(%rsp), %r11            /* G */

    /* Product 1: E = A*B, with A=rbp, B=r12 */
    /* E address = r9 (still valid) */
    mov %rdi, %rbx                 /* i=0 */
.Lp1_i:
    cmp %rdi, %rbx
    jge .Lp1_done
    /* zero E row */
    mov %rsi, %rax
    imul %rbx, %rax
    lea (%r9,%rax,8), %r13         /* row of E */
    xor %ecx, %ecx
    mov %rsi, %r10
    and $-4, %r10
    vxorps %ymm0, %ymm0, %ymm0
.Lp1_zero_vec:
    cmp %r10, %rcx
    jge .Lp1_zero_tail
    vmovups %ymm0, (%r13,%rcx,8)
    add $4, %rcx
    jmp .Lp1_zero_vec
.Lp1_zero_tail:
    cmp %rsi, %rcx
    jge .Lp1_zero_done
    movq $0, (%r13,%rcx,8)
    inc %rcx
    jmp .Lp1_zero_tail
.Lp1_zero_done:

    /* k loop over nk (rdx) */
    xor %r8d, %r8d
.Lp1_k:
    cmp %rdx, %r8
    jge .Lp1_next_i
    mov %rdx, %rax
    imul %rbx, %rax
    add %r8, %rax
    vbroadcastsd (%rbp,%rax,8), %ymm0
    /* B[k][*] = r12 + k*nj*8 */
    mov %rsi, %rax
    imul %r8, %rax
    lea (%r12,%rax,8), %r14        /* row of B */
    xor %ecx, %ecx
.Lp1_vec:
    cmp %r10, %rcx
    jge .Lp1_scalar
    vmovups (%r13,%rcx,8), %ymm1
    vmovups (%r14,%rcx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rcx,8)
    add $4, %rcx
    jmp .Lp1_vec
.Lp1_scalar:
    cmp %rsi, %rcx
    jge .Lp1_k_next
    movsd (%r13,%rcx,8), %xmm1
    movsd (%r14,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r13,%rcx,8)
    inc %rcx
    jmp .Lp1_scalar
.Lp1_k_next:
    inc %r8
    jmp .Lp1_k
.Lp1_next_i:
    inc %rbx
    jmp .Lp1_i
.Lp1_done:

    /* Product 2: F = C*D, C=r14, D=r15 */
    /* F at r13 (we just used r13 for E, but now need it for F) — we'll use r12 for F? Let's use stack: F is at 72(%rsp) */
    movq 72(%rsp), %r13            /* F */
    movq 80(%rsp), %r14            /* C */
    movq 88(%rsp), %r15            /* D */

    /* p=nj, r=nm, q=nl */
    mov %rsi, %rbx
.Lp2_i:
    cmp %rsi, %rbx
    jge .Lp2_done
    /* zero F row: r13 + i*nl*8 */
    mov %rcx, %rax
    imul %rbx, %rax
    lea (%r13,%rax,8), %rbp        /* row of F */
    xor %r9d, %r9d
    mov %rcx, %r10
    and $-4, %r10
    vxorps %ymm0, %ymm0, %ymm0
.Lp2_zero_vec:
    cmp %r10, %r9
    jge .Lp2_zero_tail
    vmovups %ymm0, (%rbp,%r9,8)
    add $4, %r9
    jmp .Lp2_zero_vec
.Lp2_zero_tail:
    cmp %rcx, %r9
    jge .Lp2_zero_done
    movq $0, (%rbp,%r9,8)
    inc %r9
    jmp .Lp2_zero_tail
.Lp2_zero_done:

    /* k loop over nm (r8) */
    xor %r11d, %r11d               /* k=0 */
.Lp2_k:
    cmp %r8, %r11
    jge .Lp2_next_i
    /* C[i][k] = r14 + (i*nm + k)*8 */
    mov %r8, %rax
    imul %rbx, %rax
    add %r11, %rax
    vbroadcastsd (%r14,%rax,8), %ymm0
    /* D[k][*] = r15 + k*nl*8 */
    mov %rcx, %rax
    imul %r11, %rax
    lea (%r15,%rax,8), %r12        /* row of D */
    xor %r9d, %r9d
.Lp2_vec:
    cmp %r10, %r9
    jge .Lp2_scalar
    vmovups (%rbp,%r9,8), %ymm1
    vmovups (%r12,%r9,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%rbp,%r9,8)
    add $4, %r9
    jmp .Lp2_vec
.Lp2_scalar:
    cmp %rcx, %r9
    jge .Lp2_k_next
    movsd (%rbp,%r9,8), %xmm1
    movsd (%r12,%r9,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rbp,%r9,8)
    inc %r9
    jmp .Lp2_scalar
.Lp2_k_next:
    inc %r11
    jmp .Lp2_k
.Lp2_next_i:
    inc %rbx
    jmp .Lp2_i
.Lp2_done:

    /* Product 3: G = E*F, where E is r9 (still valid), F is r13 (still valid) */
    /* G at 96(%rsp) = r11 (reload) */
    movq 96(%rsp), %r11            /* G */

    /* p=ni, r=nj, q=nl */
    mov %rdi, %rbx
.Lp3_i:
    cmp %rdi, %rbx
    jge .Lp3_done
    /* zero G row: r11 + i*nl*8 */
    mov %rcx, %rax
    imul %rbx, %rax
    lea (%r11,%rax,8), %rbp        /* row of G */
    xor %r9d, %r9d
    mov %rcx, %r10
    and $-4, %r10
    vxorps %ymm0, %ymm0, %ymm0
.Lp3_zero_vec:
    cmp %r10, %r9
    jge .Lp3_zero_tail
    vmovups %ymm0, (%rbp,%r9,8)
    add $4, %r9
    jmp .Lp3_zero_vec
.Lp3_zero_tail:
    cmp %rcx, %r9
    jge .Lp3_zero_done
    movq $0, (%rbp,%r9,8)
    inc %r9
    jmp .Lp3_zero_tail
.Lp3_zero_done:

    /* k loop over nj (rsi) */
    xor %r8d, %r8d
.Lp3_k:
    cmp %rsi, %r8
    jge .Lp3_next_i
    /* E[i][k] = r9 + (i*nj + k)*8 */
    mov %rsi, %rax
    imul %rbx, %rax
    add %r8, %rax
    vbroadcastsd (%r9,%rax,8), %ymm0
    /* F[k][*] = r13 + k*nl*8 */
    mov %rcx, %rax
    imul %r8, %rax
    lea (%r13,%rax,8), %r12        /* row of F */
    xor %r9d, %r9d
.Lp3_vec:
    cmp %r10, %r9
    jge .Lp3_scalar
    vmovups (%rbp,%r9,8), %ymm1
    vmovups (%r12,%r9,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%rbp,%r9,8)
    add $4, %r9
    jmp .Lp3_vec
.Lp3_scalar:
    cmp %rcx, %r9
    jge .Lp3_k_next
    movsd (%rbp,%r9,8), %xmm1
    movsd (%r12,%r9,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rbp,%r9,8)
    inc %r9
    jmp .Lp3_scalar
.Lp3_k_next:
    inc %r8
    jmp .Lp3_k
.Lp3_next_i:
    inc %rbx
    jmp .Lp3_i
.Lp3_done:

    /* cleanup */
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
