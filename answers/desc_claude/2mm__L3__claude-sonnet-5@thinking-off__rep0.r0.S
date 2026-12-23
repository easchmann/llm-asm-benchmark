/* call-id: 474595 */
.text
.globl mm2
.type mm2,@function

/*
void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)

Entry:
  rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
  stack: [rsp+8]=B [rsp+16]=C [rsp+24]=D
*/

mm2:
    movq    8(%rsp), %r10        /* B */
    movq    16(%rsp), %r11       /* C */
    movq    24(%rsp), %rax       /* D */

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    push    %rax                 /* [rsp] = D pointer; stack now 16B-aligned */

    movq    %rdi, %r12           /* ni */
    movq    %rsi, %r13           /* nj */
    movq    %rdx, %r14           /* nk */
    movq    %rcx, %r15           /* nl */
    movq    %r8,  %rbx           /* tmp */
    movq    %r9,  %rbp           /* A */

    movsd   %xmm0, %xmm14        /* alpha */
    movsd   %xmm1, %xmm15        /* beta */

    /* ---- Step 1: tmp = alpha * (A * B), sizes ni x nj ---- */
    xorq    %r8, %r8             /* i */
s1_i:
    cmpq    %r12, %r8
    jge     s1_done

    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%rbp, %rax, 8), %r9    /* &A[i][0] */

    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rbx, %rax, 8), %rdi   /* &tmp[i][0] */

    /* zero tmp row */
    xorq    %rcx, %rcx
s1_zero:
    cmpq    %r13, %rcx
    jge     s1_zero_done
    movq    $0, (%rdi, %rcx, 8)
    incq    %rcx
    jmp     s1_zero
s1_zero_done:

    xorq    %rdx, %rdx              /* k */
s1_k:
    cmpq    %r14, %rdx
    jge     s1_k_done

    movsd   (%r9, %rdx, 8), %xmm1   /* a_ik */

    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r10, %rax, 8), %rsi   /* &B[k][0] */

    xorq    %rcx, %rcx              /* j */
s1_j:
    movq    %r13, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      s1_j_scalar

    vmovddup %xmm1, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vmovupd (%rsi, %rcx, 8), %ymm2
    vmulpd  %ymm2, %ymm3, %ymm4
    vmovupd (%rdi, %rcx, 8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r13, %rcx
    jl      s1_j
    jmp     s1_j_done

s1_j_scalar:
    cmpq    %r13, %rcx
    jge     s1_j_done
    movsd   (%rsi, %rcx, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rdi, %rcx, 8), %xmm2
    movsd   %xmm2, (%rdi, %rcx, 8)
    incq    %rcx
    jmp     s1_j_scalar

s1_j_done:
    incq    %rdx
    jmp     s1_k
s1_k_done:

    /* scale tmp row by alpha */
    xorq    %rcx, %rcx
s1_scale:
    movq    %r13, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      s1_scale_scalar

    vmovddup %xmm14, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vmovupd (%rdi, %rcx, 8), %ymm2
    vmulpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%rdi, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r13, %rcx
    jl      s1_scale
    jmp     s1_scale_done

s1_scale_scalar:
    cmpq    %r13, %rcx
    jge     s1_scale_done
    movsd   (%rdi, %rcx, 8), %xmm2
    mulsd   %xmm14, %xmm2
    movsd   %xmm2, (%rdi, %rcx, 8)
    incq    %rcx
    jmp     s1_scale_scalar

s1_scale_done:
    incq    %r8
    jmp     s1_i

s1_done:

    /* ---- Step 2: D = beta*D + tmp * C, sizes ni x nl, nj inner ---- */
    movq    0(%rsp), %r9            /* D pointer */

    xorq    %r8, %r8                /* i */
s2_i:
    cmpq    %r12, %r8
    jge     s2_done

    movq    %r8, %rax
    imulq   %r15, %rax
    leaq    (%r9, %rax, 8), %rdi    /* &D[i][0] */

    /* scale D row by beta */
    xorq    %rcx, %rcx
s2_scale:
    movq    %r15, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      s2_scale_scalar

    vmovddup %xmm15, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vmovupd (%rdi, %rcx, 8), %ymm2
    vmulpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%rdi, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r15, %rcx
    jl      s2_scale
    jmp     s2_scale_done

s2_scale_scalar:
    cmpq    %r15, %rcx
    jge     s2_scale_done
    movsd   (%rdi, %rcx, 8), %xmm2
    mulsd   %xmm15, %xmm2
    movsd   %xmm2, (%rdi, %rcx, 8)
    incq    %rcx
    jmp     s2_scale_scalar

s2_scale_done:

    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rbx, %rax, 8), %rsi   /* &tmp[i][0] */

    xorq    %rdx, %rdx              /* j */
s2_j:
    cmpq    %r13, %rdx
    jge     s2_j_done

    movsd   (%rsi, %rdx, 8), %xmm1  /* t = tmp[i][j] */

    movq    %rdx, %rax
    imulq   %r15, %rax
    leaq    (%r11, %rax, 8), %r14   /* &C[j][0]; r14(nk) not needed anymore */

    xorq    %rcx, %rcx              /* l */
s2_l:
    movq    %r15, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      s2_l_scalar

    vmovddup %xmm1, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vmovupd (%r14, %rcx, 8), %ymm2
    vmulpd  %ymm2, %ymm3, %ymm4
    vmovupd (%rdi, %rcx, 8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r15, %rcx
    jl      s2_l
    jmp     s2_l_done

s2_l_scalar:
    cmpq    %r15, %rcx
    jge     s2_l_done
    movsd   (%r14, %rcx, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rdi, %rcx, 8), %xmm2
    movsd   %xmm2, (%rdi, %rcx, 8)
    incq    %rcx
    jmp     s2_l_scalar

s2_l_done:
    incq    %rdx
    jmp     s2_j

s2_j_done:
    incq    %r8
    jmp     s2_i

s2_done:
    addq    $8, %rsp             /* discard saved D pointer slot */
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size mm2, .-mm2
