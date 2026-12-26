    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* stack args after 6 pushes: ret@rsp, B=56, C=64, D=72 */
    movq 56(%rsp), %r10        /* r10 = B */
    movq 64(%rsp), %r11        /* r11 = C */
    movq 72(%rsp), %r12        /* r12 = D */
    /* rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, xmm0=alpha, xmm1=beta */

    /* ---------------- phase 1: tmp = alpha * A * B ---------------- */
    movq %r9, %r14             /* r14 = &A[i][*], starts at A base */
    movq %r8, %r13             /* r13 = &tmp[i][*], starts at tmp base */
    movq %rsi, %r9
    andq $-4, %r9              /* r9 = nj & -4 (vector limit) */
    vxorpd %ymm4, %ymm4, %ymm4 /* zero vector */
    xorl %ebx, %ebx            /* i = 0 */

.L1_i:
    /* zero the tmp row */
    xorl %eax, %eax            /* j = 0 */
.L1_zero_vec:
    cmpq %r9, %rax
    jge .L1_zero_scalar
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_zero_vec
.L1_zero_scalar:
    cmpq %rsi, %rax
    jge .L1_zero_done
    movq $0, (%r13,%rax,8)
    addq $1, %rax
    jmp .L1_zero_scalar
.L1_zero_done:

    xorl %ebp, %ebp            /* k = 0 */
    movq %r10, %r15            /* r15 = &B[k][*], starts at B base */
.L1_k:
    cmpq %rdx, %rbp
    jge .L1_k_done
    vmovsd (%r14,%rbp,8), %xmm2
    vmulsd %xmm2, %xmm0, %xmm2      /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2
    xorl %eax, %eax            /* j = 0 */
.L1_k_vec:
    cmpq %r9, %rax
    jge .L1_k_scalar
    vmovupd (%r13,%rax,8), %ymm5
    vmulpd (%r15,%rax,8), %ymm2, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_k_vec
.L1_k_scalar:
    cmpq %rsi, %rax
    jge .L1_k_next
    vmovsd (%r15,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd (%r13,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%r13,%rax,8)
    addq $1, %rax
    jmp .L1_k_scalar
.L1_k_next:
    addq $1, %rbp
    lea (%r15,%rsi,8), %r15    /* B row += 8*nj */
    jmp .L1_k
.L1_k_done:
    addq $1, %rbx
    lea (%r13,%rsi,8), %r13    /* tmp row += 8*nj */
    lea (%r14,%rdx,8), %r14    /* A row += 8*nk */
    cmpq %rdi, %rbx
    jl .L1_i

    /* ---------------- phase 2: D = beta * D + tmp * C ---------------- */
    vbroadcastsd %xmm1, %ymm3  /* ymm3 = beta broadcast */
    movq %rcx, %r9
    andq $-4, %r9              /* r9 = nl & -4 (vector limit) */
    movq %r8, %r13             /* r13 = &tmp[i][*] */
    movq %r12, %r14            /* r14 = &D[i][*] */
    xorl %ebx, %ebx            /* i = 0 */

.L2_i:
    cmpq %rdi, %rbx
    jge .L2_done
    /* scale D row by beta */
    xorl %eax, %eax            /* l = 0 */
.L2_scale_vec:
    cmpq %r9, %rax
    jge .L2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_scale_vec
.L2_scale_scalar:
    cmpq %rcx, %rax
    jge .L2_scale_done
    vmovsd (%r14,%rax,8), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    addq $1, %rax
    jmp .L2_scale_scalar
.L2_scale_done:

    xorl %ebp, %ebp            /* j = 0 */
    movq %r11, %r15            /* r15 = &C[j][*], starts at C base */
.L2_j:
    cmpq %rsi, %rbp
    jge .L2_j_done
    vbroadcastsd (%r13,%rbp,8), %ymm2   /* ymm2 = tmp[i][j] */
    xorl %eax, %eax            /* l = 0 */
.L2_j_vec:
    cmpq %r9, %rax
    jge .L2_j_scalar
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd (%r15,%rax,8), %ymm2, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_j_vec
.L2_j_scalar:
    cmpq %rcx, %rax
    jge .L2_j_next
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r14,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    addq $1, %rax
    jmp .L2_j_scalar
.L2_j_next:
    addq $1, %rbp
    lea (%r15,%rcx,8), %r15    /* C row += 8*nl */
    jmp .L2_j
.L2_j_done:
    addq $1, %rbx
    lea (%r13,%rsi,8), %r13    /* tmp row += 8*nj */
    lea (%r14,%rcx,8), %r14    /* D row += 8*nl */
    jmp .L2_i
.L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
