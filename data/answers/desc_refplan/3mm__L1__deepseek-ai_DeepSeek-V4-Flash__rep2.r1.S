/* mm3.S - implementation of mm3 function */
.globl mm3
.text

mm3:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    /* Load stack arguments */
    movq 56(%rsp), %r12   /* A */
    movq 64(%rsp), %r13   /* B */
    movq 72(%rsp), %r14   /* F */
    movq 80(%rsp), %r15   /* C */
    movq 88(%rsp), %rax   /* D */
    movq %rax, 40(%rsp)   /* save D for later use */
    movq 96(%rsp), %rax   /* G */
    movq %rax, 48(%rsp)   /* save G for later use */

    /* Save original dimensions - use stack for the ones we need */
    pushq %rdi   /* ni */
    pushq %rsi   /* nj */
    pushq %rdx   /* nk */
    pushq %rcx   /* nl */
    pushq %r8    /* nm */
    /* Now stack has: D at 0, G at 8, ni at 16, nj at 24, nk at 32, nl at 40, nm at 48 */

    /* ---- Product 1: E = A * B, p=ni, r=nk, q=nj ---- */
    movq 16(%rsp), %rdi   /* ni */
    movq 24(%rsp), %rsi   /* nj */
    movq 32(%rsp), %rdx   /* nk */
    movq %rdx, %r8        /* r = nk */
    movq %rsi, %r9        /* q = nj */
    
    /* r10 = q & -4 for vector part */
    movq %r9, %r10
    andq $-4, %r10

    /* Row loop */
    xorl %ebx, %ebx       /* i = 0 */
.L1_i:
    cmpq %rdi, %rbx
    jge .L1_done

    /* Zero row i of E */
    imulq %r9, %rbx, %rax
    leaq (%r9,%rax), %rbp   /* E + i*nj */
    addq %r12, %rax         /* actually use r12 for E? No, E in r9 */
    movq %r9, %r11          /* use r11 as temp for zeroing */
    leaq (%r9,%rbx,8), %r13 /* need E + i*nj*8 */
    /* Wait - fix: E is r9, need pointer to row i */
    movq %r9, %r13
    imulq %r9, %rbx, %rax   /* i*nj */
    leaq (%r13,%rax,8), %r13 /* row i of E */

    /* Zero vector part */
    xorl %ecx, %ecx
.L1_zar:
    cmpq %r10, %rcx
    jge .L1_zar_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L1_zar
.L1_zar_done:
    /* Zero scalar tail */
.L1_zst:
    cmpq %r9, %rcx
    jge .L1_zst_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_zst
.L1_zst_done:

    /* k loop for row i */
    xorl %r8d, %r8d       /* k = 0 */
.L1_k:
    cmpq %rdx, %r8
    jge .L1_k_done

    /* A pointer = A + (i*nk + k) */
    movq 56(%rsp), %rax   /* A */
    imulq %rdx, %rbx, %r14 /* i*nk */
    leaq (%r14,%r8), %r14  /* i*nk + k */
    leaq (%rax,%r14,8), %r15 /* address of A[i][k] */
    vbroadcastsd (%r15), %ymm0

    /* B pointer = B + k*nj */
    movq 64(%rsp), %rax   /* B */
    imulq %r9, %r8, %r14  /* k*nj */
    leaq (%rax,%r14,8), %r15 /* row k of B */

    /* Vector update: E[i][j] += A[i][k] * B[k][j] for j=0..q-4 step 4 */
    xorl %ecx, %ecx
.L1_jvec:
    cmpq %r10, %rcx
    jge .L1_jvec_done
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L1_jvec
.L1_jvec_done:
    /* Scalar tail */
.L1_jsc:
    cmpq %r9, %rcx
    jge .L1_jsc_done
    movsd (%r15,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_jsc
.L1_jsc_done:

    incq %r8
    jmp .L1_k
.L1_k_done:
    incq %rbx
    jmp .L1_i
.L1_done:

    /* ---- Product 2: F = C * D, p=nj, r=nm, q=nl ---- */
    movq 24(%rsp), %rdi   /* nj (p) */
    movq 40(%rsp), %rsi   /* nl (q) */
    movq 48(%rsp), %rdx   /* nm (r) */
    movq %rsi, %r9        /* q = nl */
    movq %rdx, %r8        /* r = nm */
    movq %r9, %r10
    andq $-4, %r10

    /* F base is r14 (saved earlier) */
    movq 72(%rsp), %r14   /* F */

    xorl %ebx, %ebx       /* i = 0 */
.L2_i:
    cmpq %rdi, %rbx
    jge .L2_done

    /* Zero row i of F */
    movq %r14, %r13
    imulq %r9, %rbx, %rax
    leaq (%r13,%rax,8), %r13 /* row i of F */

    xorl %ecx, %ecx
.L2_zar:
    cmpq %r10, %rcx
    jge .L2_zar_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L2_zar
.L2_zar_done:
.L2_zst:
    cmpq %r9, %rcx
    jge .L2_zst_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rcx,8)
    incq %rcx
    jmp .L2_zst
.L2_zst_done:

    /* k loop */
    xorl %r8d, %r8d       /* k = 0 */
.L2_k:
    cmpq %rdx, %r8
    jge .L2_k_done

    /* C pointer = C + (i*nm + k) */
    movq 80(%rsp), %rax   /* C */
    imulq %rdx, %rbx, %r15 /* i*nm */
    addq %r8, %r15        /* i*nm + k */
    leaq (%rax,%r15,8), %r15
    vbroadcastsd (%r15), %ymm0

    /* D pointer = D + k*nl */
    movq 40(%rsp), %rax   /* D (saved earlier) */
    imulq %r9, %r8, %r15  /* k*nl */
    addq %rax, %r15
    leaq (%r15,0), %r15   /* row k of D */

    xorl %ecx, %ecx
.L2_jvec:
    cmpq %r10, %rcx
    jge .L2_jvec_done
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L2_jvec
.L2_jvec_done:
.L2_jsc:
    cmpq %r9, %rcx
    jge .L2_jsc_done
    movsd (%r15,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rcx,8)
    incq %rcx
    jmp .L2_jsc
.L2_jsc_done:

    incq %r8
    jmp .L2_k
.L2_k_done:
    incq %rbx
    jmp .L2_i
.L2_done:

    /* ---- Product 3: G = E * F, p=ni, r=nj, q=nl ---- */
    movq 16(%rsp), %rdi   /* ni (p) */
    movq 24(%rsp), %rsi   /* nj (r) */
    movq 40(%rsp), %rdx   /* nl (q) */
    movq %rdx, %r9        /* q = nl */
    movq %rsi, %r8        /* r = nj */
    movq %r9, %r10
    andq $-4, %r10

    movq 48(%rsp), %rax   /* G (saved earlier) */
    movq %rax, %r14       /* G */

    xorl %ebx, %ebx       /* i = 0 */
.L3_i:
    cmpq %rdi, %rbx
    jge .L3_done

    /* Zero row i of G */
    movq %r14, %r13
    imulq %r9, %rbx, %rax
    leaq (%r13,%rax,8), %r13 /* row i of G */

    xorl %ecx, %ecx
.L3_zar:
    cmpq %r10, %rcx
    jge .L3_zar_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L3_zar
.L3_zar_done:
.L3_zst:
    cmpq %r9, %rcx
    jge .L3_zst_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rcx,8)
    incq %rcx
    jmp .L3_zst
.L3_zst_done:

    /* k loop */
    xorl %r8d, %r8d       /* k = 0 */
.L3_k:
    cmpq %rdx, %r8
    jge .L3_k_done

    /* E pointer = E + (i*nj + k) */
    movq %r9, %rax        /* E is r9; use it */
    imulq %rsi, %rbx, %r15 /* i*nj */
    addq %r8, %r15        /* i*nj + k */
    leaq (%r9,%r15,8), %r15
    vbroadcastsd (%r15), %ymm0

    /* F pointer = F + k*nl */
    movq 72(%rsp), %rax   /* F */
    imulq %r9, %r8, %r15  /* k*nl */
    leaq (%rax,%r15,8), %r15 /* row k of F */

    xorl %ecx, %ecx
.L3_jvec:
    cmpq %r10, %rcx
    jge .L3_jvec_done
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L3_jvec
.L3_jvec_done:
.L3_jsc:
    cmpq %r9, %rcx
    jge .L3_jsc_done
    movsd (%r15,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r13,%rcx,8)
    incq %rcx
    jmp .L3_jsc
.L3_jsc_done:

    incq %r8
    jmp .L3_k
.L3_k_done:
    incq %rbx
    jmp .L3_i
.L3_done:

    /* Cleanup */
    addq $48, %rsp   /* remove saved dimensions */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
