    .text
    .globl gemm
    .type gemm, @function
gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ni<=0 or nj<=0 or nk<=0 -> nothing (sizes >=1 per spec, but be safe) */
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone
    test    %rdx, %rdx
    jle     .Ldone

    /* broadcast alpha and beta */
    vbroadcastsd %xmm0, %ymm14          /* alpha */
    vbroadcastsd %xmm1, %ymm15          /* beta  */

    mov     %rdi, %r10                  /* ni */
    mov     %rdx, %r11                  /* nk */
    /* rsi = nj, rcx = C, r8 = A, r9 = B */

    mov     %rsi, %r12
    shl     $3, %r12                    /* nj*8 = row stride in bytes */

    xor     %r13, %r13                  /* i = 0 */

.Li_loop:
    /* ---- Phase 1: C[i][*] *= beta ---- */
    mov     %rcx, %rax                  /* Crow pointer */
    xor     %rbx, %rbx                  /* j = 0 */
    mov     %rsi, %r14
    and     $-4, %r14                   /* nj rounded down to multiple of 4 */

.Lbeta4:
    cmp     %r14, %rbx
    jge     .Lbeta1_pre
    vmovupd (%rax,%rbx,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rbx,8)
    add     $4, %rbx
    jmp     .Lbeta4

.Lbeta1_pre:
.Lbeta1:
    cmp     %rsi, %rbx
    jge     .Lbeta_done
    vmovsd  (%rax,%rbx,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rbx,8)
    add     $1, %rbx
    jmp     .Lbeta1

.Lbeta_done:
    /* ---- Phase 2: for k: C[i][*] += alpha*A[i][k]*B[k][*] ---- */
    mov     %r8, %r15                   /* A row i pointer */
    mov     %r9, %rdi                   /* B pointer, row 0 */
    xor     %rdx, %rdx                  /* k = 0 */

.Lk_loop:
    cmp     %r11, %rdx
    jge     .Lk_done

    vmovsd  (%r15,%rdx,8), %xmm0        /* A[i][k] */
    vmulsd  %xmm14, %xmm0, %xmm0        /* alpha*A[i][k] */
    vbroadcastsd %xmm0, %ymm13

    xor     %rbx, %rbx                  /* j = 0 */

.Lj4:
    cmp     %r14, %rbx
    jge     .Lj1
    vmovupd (%rdi,%rbx,8), %ymm1        /* B[k][j..] */
    vmovupd (%rax,%rbx,8), %ymm2        /* C[i][j..] */
    vfmadd231pd %ymm13, %ymm1, %ymm2
    vmovupd %ymm2, (%rax,%rbx,8)
    add     $4, %rbx
    jmp     .Lj4

.Lj1:
    cmp     %rsi, %rbx
    jge     .Lj_done
    vmovsd  (%rdi,%rbx,8), %xmm1
    vmovsd  (%rax,%rbx,8), %xmm2
    vfmadd231sd %xmm13, %xmm1, %xmm2
    vmovsd  %xmm2, (%rax,%rbx,8)
    add     $1, %rbx
    jmp     .Lj1

.Lj_done:
    add     %r12, %rdi                  /* B += nj*8 (next row of B) */
    add     $1, %rdx
    jmp     .Lk_loop

.Lk_done:
    add     %r12, %rcx                  /* C += nj*8 */
    mov     %r11, %rbx
    shl     $3, %rbx
    add     %rbx, %r8                   /* A += nk*8 */
    add     $1, %r13
    cmp     %r10, %r13
    jl      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
