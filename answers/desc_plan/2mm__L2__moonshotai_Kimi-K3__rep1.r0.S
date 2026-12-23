/* mm2: D = alpha*A*B*C + beta*D
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * SysV AMD64 args:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8 = tmp, r9 = A
 *   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D   (at entry, before pushes)
 */
    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    /* fetch stack args before pushing anything */
    mov     8(%rsp), %r10           /* B  */
    mov     16(%rsp), %r11          /* C  */
    mov     24(%rsp), %rax          /* D  */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %r10, %rbp              /* rbp = B base */
    mov     %r11, %rbx              /* rbx = C base */
    mov     %rax, %r12              /* r12 = D base */
    sub     $32, %rsp

    /* precomputed byte bounds:
       0(%rsp)  = (nj & -4) * 8   vector bound for nj
       8(%rsp)  = nj * 8          full nj row bytes
       16(%rsp) = (nl & -4) * 8   vector bound for nl
       24(%rsp) = nl * 8          full nl row bytes            */
    mov     %rsi, %rax
    and     $-4, %rax
    shl     $3, %rax
    mov     %rax, 0(%rsp)
    lea     0(,%rsi,8), %rax
    mov     %rax, 8(%rsp)
    mov     %rcx, %rax
    and     $-4, %rax
    shl     $3, %rax
    mov     %rax, 16(%rsp)
    lea     0(,%rcx,8), %rax
    mov     %rax, 24(%rsp)

    /* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
    vxorpd  %ymm2, %ymm2, %ymm2     /* zero register */
    xor     %eax, %eax              /* i = 0 */
    mov     %r8, %r13               /* r13 = tmp row i base */
    mov     %r9, %r15               /* r15 = A row i base */
.Lp1_i:
    cmp     %rdi, %rax
    jge     .Lp1_done

    /* zero tmp[i][0..nj-1] */
    xor     %r11d, %r11d
.Lp1_zv:
    cmp     0(%rsp), %r11
    jge     .Lp1_zt
    vmovupd %ymm2, (%r13,%r11)
    add     $32, %r11
    jmp     .Lp1_zv
.Lp1_zt:
    cmp     8(%rsp), %r11
    jge     .Lp1_zdone
    vmovsd  %xmm2, (%r13,%r11)
    add     $8, %r11
    jmp     .Lp1_zt
.Lp1_zdone:

    /* for k in 0..nk-1: tmp[i][*] += (alpha*A[i][k]) * B[k][*] */
    mov     %rbp, %r14              /* r14 = B row k base */
    xor     %r10d, %r10d            /* k = 0 */
.Lp1_k:
    cmp     %rdx, %r10
    jge     .Lp1_kdone
    vmovsd  (%r15,%r10,8), %xmm3    /* A[i][k] */
    vmulsd  %xmm0, %xmm3, %xmm3     /* t = alpha * A[i][k] */
    vbroadcastsd %xmm3, %ymm3
    xor     %r11d, %r11d            /* j byte offset = 0 */
.Lp1_jv:
    cmp     0(%rsp), %r11
    jge     .Lp1_jt
    vmovupd (%r13,%r11), %ymm5      /* tmp[i][j..j+3] */
    vmulpd  (%r14,%r11), %ymm3, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%r11)
    add     $32, %r11
    jmp     .Lp1_jv
.Lp1_jt:
    cmp     8(%rsp), %r11
    jge     .Lp1_jdone
    vmovsd  (%r14,%r11), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r13,%r11), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%r11)
    add     $8, %r11
    jmp     .Lp1_jt
.Lp1_jdone:
    lea     (%r14,%rsi,8), %r14     /* next B row (stride nj) */
    inc     %r10
    jmp     .Lp1_k
.Lp1_kdone:
    lea     (%r13,%rsi,8), %r13     /* next tmp row (stride nj) */
    lea     (%r15,%rdx,8), %r15     /* next A row (stride nk) */
    inc     %rax
    jmp     .Lp1_i
.Lp1_done:

    /* ---------------- Phase 2: D = tmp * C + beta * D ---------------- */
    vbroadcastsd %xmm1, %ymm6       /* beta in all lanes */
    xor     %eax, %eax              /* i = 0 */
    mov     %r8, %r13               /* r13 = tmp row i base */
    mov     %r12, %r15              /* r15 = D row i base */
.Lp2_i:
    cmp     %rdi, %rax
    jge     .Lp2_done

    /* D[i][*] *= beta (consumes each initial D value exactly once) */
    xor     %r11d, %r11d
.Lp2_sv:
    cmp     16(%rsp), %r11
    jge     .Lp2_st
    vmovupd (%r15,%r11), %ymm4
    vmulpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%r11)
    add     $32, %r11
    jmp     .Lp2_sv
.Lp2_st:
    cmp     24(%rsp), %r11
    jge     .Lp2_sdone
    vmovsd  (%r15,%r11), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%r11)
    add     $8, %r11
    jmp     .Lp2_st
.Lp2_sdone:

    /* for k in 0..nj-1: D[i][*] += tmp[i][k] * C[k][*] */
    mov     %rbx, %r14              /* r14 = C row k base */
    xor     %r10d, %r10d            /* k = 0 */
.Lp2_k:
    cmp     %rsi, %r10
    jge     .Lp2_kdone
    vbroadcastsd (%r13,%r10,8), %ymm3   /* tmp[i][k] broadcast */
    xor     %r11d, %r11d            /* j byte offset = 0 */
.Lp2_jv:
    cmp     16(%rsp), %r11
    jge     .Lp2_jt
    vmovupd (%r15,%r11), %ymm5      /* D[i][j..j+3] */
    vmulpd  (%r14,%r11), %ymm3, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r15,%r11)
    add     $32, %r11
    jmp     .Lp2_jv
.Lp2_jt:
    cmp     24(%rsp), %r11
    jge     .Lp2_jdone
    vmovsd  (%r14,%r11), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r15,%r11), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r15,%r11)
    add     $8, %r11
    jmp     .Lp2_jt
.Lp2_jdone:
    lea     (%r14,%rcx,8), %r14     /* next C row (stride nl) */
    inc     %r10
    jmp     .Lp2_k
.Lp2_kdone:
    lea     (%r13,%rsi,8), %r13     /* next tmp row (stride nj) */
    lea     (%r15,%rcx,8), %r15     /* next D row (stride nl) */
    inc     %rax
    jmp     .Lp2_i
.Lp2_done:

    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
