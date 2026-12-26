    .text
    .globl  mm2
    .type   mm2, @function

/* void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *  rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *  xmm0 = alpha, xmm1 = beta
 *  r8 = tmp, r9 = A
 *  B, C, D on the stack (7th, 8th, 9th integer slots)
 *
 * Register use after setup:
 *  r10 = B base, r11 = C base, rbx = D base
 *  ymm2 = alpha (broadcast), ymm3 = beta (broadcast)
 *  r12 = i, r13 = k / j, r14 = tmp row ptr, r15 = A row / D row ptr
 *  r9  = B row / C row ptr, rax = column index, rbp = scratch
 */
mm2:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     56(%rsp), %r10        /* B */
    mov     64(%rsp), %r11        /* C */
    mov     72(%rsp), %rbx        /* D */

    vbroadcastsd %xmm0, %ymm2     /* alpha */
    vbroadcastsd %xmm1, %ymm3     /* beta  */

/*--------------------------------------------------------------
 * tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
 *------------------------------------------------------------*/
    mov     %r8, %r14             /* tmpRow = tmp          */
    mov     %r9, %r15             /* ARow   = A            */
    xor     %r12d, %r12d          /* i = 0                 */
.Li1:
    cmp     %rdi, %r12
    jge     .Li1_done

    /* zero tmpRow[0 .. nj) */
    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %eax, %eax
.Lz_vec:
    lea     4(%rax), %rbp
    cmp     %rsi, %rbp
    jg      .Lz_tail_chk
    vmovupd %ymm4, (%r14,%rax,8)
    mov     %rbp, %rax
    jmp     .Lz_vec
.Lz_tail_chk:
    cmp     %rsi, %rax
    jge     .Lz_done
.Lz_tail:
    vmovsd  %xmm4, (%r14,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jl      .Lz_tail
.Lz_done:

    mov     %r10, %r9             /* BRow = B              */
    xor     %r13d, %r13d          /* k = 0                 */
.Lk1:
    cmp     %rdx, %r13
    jge     .Lk1_done

    /* a = alpha * A[i][k], broadcast */
    vmovsd  (%r15,%r13,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm5
    vbroadcastsd %xmm5, %ymm5

    /* tmpRow[j] += a * BRow[j]  for all j */
    xor     %eax, %eax
.Lj1_vec:
    lea     4(%rax), %rbp
    cmp     %rsi, %rbp
    jg      .Lj1_tail_chk
    vmovupd (%r9,%rax,8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm6
    vmovupd (%r14,%rax,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r14,%rax,8)
    mov     %rbp, %rax
    jmp     .Lj1_vec
.Lj1_tail_chk:
    cmp     %rsi, %rax
    jge     .Lj1_done
.Lj1_tail:
    vmovsd  (%r9,%rax,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm6
    vmovsd  (%r14,%rax,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r14,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jl      .Lj1_tail
.Lj1_done:

    lea     (%r9,%rsi,8), %r9     /* BRow += nj            */
    inc     %r13
    jmp     .Lk1
.Lk1_done:

    lea     (%r14,%rsi,8), %r14   /* tmpRow += nj          */
    lea     (%r15,%rdx,8), %r15   /* ARow   += nk          */
    inc     %r12
    jmp     .Li1
.Li1_done:

/*--------------------------------------------------------------
 * D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
 *------------------------------------------------------------*/
    mov     %r8, %r14             /* tmpRow = tmp          */
    mov     %rbx, %r15            /* DRow   = D            */
    xor     %r12d, %r12d          /* i = 0                 */
.Li2:
    cmp     %rdi, %r12
    jge     .Li2_done

    /* DRow[l] *= beta  for all l */
    xor     %eax, %eax
.Ls_vec:
    lea     4(%rax), %rbp
    cmp     %rcx, %rbp
    jg      .Ls_tail_chk
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rax,8)
    mov     %rbp, %rax
    jmp     .Ls_vec
.Ls_tail_chk:
    cmp     %rcx, %rax
    jge     .Ls_done
.Ls_tail:
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Ls_tail
.Ls_done:

    mov     %r11, %r9             /* CRow = C              */
    xor     %r13d, %r13d          /* j = 0                 */
.Lj2:
    cmp     %rsi, %r13
    jge     .Lj2_done

    /* t = tmp[i][j], broadcast */
    vmovsd  (%r14,%r13,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    /* DRow[l] += t * CRow[l]  for all l */
    xor     %eax, %eax
.Ll_vec:
    lea     4(%rax), %rbp
    cmp     %rcx, %rbp
    jg      .Ll_tail_chk
    vmovupd (%r9,%rax,8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm6
    vmovupd (%r15,%rax,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%rax,8)
    mov     %rbp, %rax
    jmp     .Ll_vec
.Ll_tail_chk:
    cmp     %rcx, %rax
    jge     .Ll_done
.Ll_tail:
    vmovsd  (%r9,%rax,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm6
    vmovsd  (%r15,%rax,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r15,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Ll_tail
.Ll_done:

    lea     (%r9,%rcx,8), %r9     /* CRow += nl            */
    inc     %r13
    jmp     .Lj2
.Lj2_done:

    lea     (%r14,%rsi,8), %r14   /* tmpRow += nj          */
    lea     (%r15,%rcx,8), %r15   /* DRow   += nl          */
    inc     %r12
    jmp     .Li2
.Li2_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
