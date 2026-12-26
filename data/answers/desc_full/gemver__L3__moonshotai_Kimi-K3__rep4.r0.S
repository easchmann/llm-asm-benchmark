    .text
    .globl  gemver
    .type   gemver, @function

/* void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64 argument locations:
 *   rdi = n, xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   w, x, y, z on the stack (in that order)
 */
gemver:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* after 5 pushes: w=48(%rsp), x=56(%rsp), y=64(%rsp), z=72(%rsp) */

    mov     %rdi, %rbx          # rbx = n
    mov     %rsi, %r12          # r12 = A

    /* -------------------------------------------------- *
     * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]      *
     * rdx = u1, rcx = v1, r8 = u2, r9 = v2               *
     * -------------------------------------------------- */
    xor     %r13, %r13          # i = 0
    mov     %r12, %r14          # r14 = &A[i][0]
.Lp1_i:
    cmp     %rbx, %r13
    jge     .Lp1_done
    vmovsd  (%rdx,%r13,8), %xmm6
    vbroadcastsd %xmm6, %ymm6           # broadcast u1[i]
    vmovsd  (%r8,%r13,8), %xmm7
    vbroadcastsd %xmm7, %ymm7           # broadcast u2[i]
    xor     %r15, %r15          # j = 0
    mov     %rbx, %rax
    and     $-4, %rax           # vector part limit (n rounded down to 4)
.Lp1_jv:
    cmp     %rax, %r15
    jge     .Lp1_jtchk
    vmovupd (%r14,%r15,8), %ymm4
    vmulpd  (%rcx,%r15,8), %ymm6, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  (%r9,%r15,8), %ymm7, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%r15,8)
    add     $4, %r15
    jmp     .Lp1_jv
.Lp1_jtchk:
    cmp     %rbx, %r15
    jge     .Lp1_nextrow
.Lp1_jt:
    vmovsd  (%r14,%r15,8), %xmm4
    vmulsd  (%rcx,%r15,8), %xmm6, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  (%r9,%r15,8), %xmm7, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%r15,8)
    inc     %r15
    cmp     %rbx, %r15
    jl      .Lp1_jt
.Lp1_nextrow:
    lea     (%r14,%rbx,8), %r14 # advance row pointer by n doubles
    inc     %r13
    jmp     .Lp1_i
.Lp1_done:

    /* -------------------------------------------------- *
     * Phase 2: x[j] += beta * sum_i A[i][j]*y[i] + z[j]  *
     * -------------------------------------------------- */
    mov     56(%rsp), %r13      # r13 = x
    mov     72(%rsp), %r14      # r14 = z

    /* x += z */
    xor     %r15, %r15          # j = 0
    mov     %rbx, %rax
    and     $-4, %rax
.Lp2z_v:
    cmp     %rax, %r15
    jge     .Lp2z_tchk
    vmovupd (%r13,%r15,8), %ymm4
    vaddpd  (%r14,%r15,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%r15,8)
    add     $4, %r15
    jmp     .Lp2z_v
.Lp2z_tchk:
    cmp     %rbx, %r15
    jge     .Lp2z_done
.Lp2z_t:
    vmovsd  (%r13,%r15,8), %xmm4
    vaddsd  (%r14,%r15,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%r15,8)
    inc     %r15
    cmp     %rbx, %r15
    jl      .Lp2z_t
.Lp2z_done:

    /* x += beta*y[i]*A[i][:] for each i */
    mov     64(%rsp), %r14      # r14 = y
    mov     %r12, %rcx          # rcx = &A[i][0]
    xor     %rdx, %rdx          # i = 0
.Lp2_i:
    cmp     %rbx, %rdx
    jge     .Lp2_done
    vmovsd  (%r14,%rdx,8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6         # beta * y[i]
    vbroadcastsd %xmm6, %ymm6
    xor     %r15, %r15          # j = 0
    mov     %rbx, %rax
    and     $-4, %rax
.Lp2_jv:
    cmp     %rax, %r15
    jge     .Lp2_jtchk
    vmovupd (%r13,%r15,8), %ymm4
    vmulpd  (%rcx,%r15,8), %ymm6, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%r15,8)
    add     $4, %r15
    jmp     .Lp2_jv
.Lp2_jtchk:
    cmp     %rbx, %r15
    jge     .Lp2_nextrow
.Lp2_jt:
    vmovsd  (%r13,%r15,8), %xmm4
    vmulsd  (%rcx,%r15,8), %xmm6, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%r15,8)
    inc     %r15
    cmp     %rbx, %r15
    jl      .Lp2_jt
.Lp2_nextrow:
    lea     (%rcx,%rbx,8), %rcx # advance row pointer
    inc     %rdx
    jmp     .Lp2_i
.Lp2_done:

    /* -------------------------------------------------- *
     * Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]        *
     * -------------------------------------------------- */
    mov     48(%rsp), %r14      # r14 = w
    mov     %r12, %rcx          # rcx = &A[i][0]
    xor     %rdx, %rdx          # i = 0
.Lp3_i:
    cmp     %rbx, %rdx
    jge     .Lp3_done
    vxorpd  %ymm2, %ymm2, %ymm2         # accumulator 0
    vxorpd  %ymm3, %ymm3, %ymm3         # accumulator 1
    xor     %r15, %r15          # j = 0
    mov     %rbx, %rax
    and     $-8, %rax           # 8-wide limit
.Lp3_jv8:
    cmp     %rax, %r15
    jge     .Lp3_v8done
    vmovupd (%rcx,%r15,8), %ymm4
    vmulpd  (%r13,%r15,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd 32(%rcx,%r15,8), %ymm4
    vmulpd  32(%r13,%r15,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    add     $8, %r15
    jmp     .Lp3_jv8
.Lp3_v8done:
    vaddpd  %ymm3, %ymm2, %ymm2
    mov     %rbx, %rax
    and     $-4, %rax           # 4-wide limit
.Lp3_jv4:
    cmp     %rax, %r15
    jge     .Lp3_hsum
    vmovupd (%rcx,%r15,8), %ymm4
    vmulpd  (%r13,%r15,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $4, %r15
    jmp     .Lp3_jv4
.Lp3_hsum:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2         # xmm2 = dot product so far
.Lp3_jtchk:
    cmp     %rbx, %r15
    jge     .Lp3_store
.Lp3_jt:
    vmovsd  (%rcx,%r15,8), %xmm4
    vmulsd  (%r13,%r15,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    inc     %r15
    cmp     %rbx, %r15
    jl      .Lp3_jt
.Lp3_store:
    vmulsd  %xmm0, %xmm2, %xmm2         # alpha * dot
    vmovsd  (%r14,%rdx,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rdx,8)
    lea     (%rcx,%rbx,8), %rcx # advance row pointer
    inc     %rdx
    jmp     .Lp3_i
.Lp3_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
