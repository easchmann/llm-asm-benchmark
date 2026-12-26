    .text
    .globl  mm2
    .type   mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Arguments (System V AMD64):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack at entry:  B = 8(%rsp), C = 16(%rsp), D = 24(%rsp)
# After the 6 pushes below: B = 56(%rsp), C = 64(%rsp), D = 72(%rsp).

mm2:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     56(%rsp), %r10              # r10 = B
    mov     64(%rsp), %r11              # r11 = C
    mov     72(%rsp), %r12              # r12 = D

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    mov     %r9, %r14                   # r14 = &A[i][0] (row 0)
    mov     %rsi, %r9
    and     $-4, %r9                    # r9 = nj & -4
    xor     %ebx, %ebx                  # i = 0
    mov     %r8, %r13                   # r13 = &tmp[i][0]

.Lp1_row:
    cmp     %rdi, %rbx
    jge     .Lp1_done

    # tmp[i][0..nj) = 0.0
    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %eax, %eax                  # j = 0
.Lp1_zvec:
    cmp     %r9, %rax
    jge     .Lp1_ztail
    vmovupd %ymm4, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lp1_zvec
.Lp1_ztail:
    cmp     %rsi, %rax
    jge     .Lp1_kinit
    vmovsd  %xmm4, (%r13,%rax,8)
    add     $1, %rax
    jmp     .Lp1_ztail

.Lp1_kinit:
    xor     %ebp, %ebp                  # k = 0
    mov     %r10, %r15                  # r15 = &B[k][0] (row 0)
.Lp1_k:
    cmp     %rdx, %rbp
    jge     .Lp1_row_next

    # s = alpha * A[i][k], broadcast to all 4 lanes of ymm2
    vmovsd  (%r14,%rbp,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vunpcklpd %xmm5, %xmm5, %xmm5       # duplicate s into both doubles of xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm2 # ymm2 = [s, s, s, s]

    # tmp[i][j] += s * B[k][j]
    xor     %eax, %eax                  # j = 0
.Lp1_jvec:
    cmp     %r9, %rax
    jge     .Lp1_jtail
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  (%r15,%rax,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lp1_jvec
.Lp1_jtail:
    cmp     %rsi, %rax
    jge     .Lp1_k_next
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%r15,%rax,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    add     $1, %rax
    jmp     .Lp1_jtail

.Lp1_k_next:
    add     $1, %rbp
    lea     (%r15,%rsi,8), %r15         # r15 += 8*nj (next row of B)
    jmp     .Lp1_k
.Lp1_row_next:
    add     $1, %rbx
    lea     (%r13,%rsi,8), %r13         # r13 += 8*nj (next row of tmp)
    lea     (%r14,%rdx,8), %r14         # r14 += 8*nk (next row of A)
    jmp     .Lp1_row
.Lp1_done:

    # ---------------- Phase 2: D = beta * D + tmp * C ----------------
    vunpcklpd %xmm1, %xmm1, %xmm1       # duplicate beta into both doubles
    vinsertf128 $1, %xmm1, %ymm1, %ymm3 # ymm3 = [beta, beta, beta, beta]

    mov     %rcx, %r9
    and     $-4, %r9                    # r9 = nl & -4
    xor     %ebx, %ebx                  # i = 0
    mov     %r8, %r13                   # r13 = &tmp[i][0] (row 0)
    mov     %r12, %r14                  # r14 = &D[i][0] (row 0)

.Lp2_row:
    cmp     %rdi, %rbx
    jge     .Lp2_done

    # D[i][0..nl) *= beta
    xor     %eax, %eax                  # l = 0
.Lp2_svec:
    cmp     %r9, %rax
    jge     .Lp2_stail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4, %rax
    jmp     .Lp2_svec
.Lp2_stail:
    cmp     %rcx, %rax
    jge     .Lp2_jinit
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm1, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    add     $1, %rax
    jmp     .Lp2_stail

.Lp2_jinit:
    xor     %ebp, %ebp                  # j = 0
    mov     %r11, %r15                  # r15 = &C[j][0] (row 0)
.Lp2_j:
    cmp     %rsi, %rbp
    jge     .Lp2_row_next

    vbroadcastsd (%r13,%rbp,8), %ymm2   # ymm2 = tmp[i][j] x4

    # D[i][l] += tmp[i][j] * C[j][l]
    xor     %eax, %eax                  # l = 0
.Lp2_lvec:
    cmp     %r9, %rax
    jge     .Lp2_ltail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  (%r15,%rax,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4, %rax
    jmp     .Lp2_lvec
.Lp2_ltail:
    cmp     %rcx, %rax
    jge     .Lp2_j_next
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  (%r15,%rax,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    add     $1, %rax
    jmp     .Lp2_ltail

.Lp2_j_next:
    add     $1, %rbp
    lea     (%r15,%rcx,8), %r15         # r15 += 8*nl (next row of C)
    jmp     .Lp2_j
.Lp2_row_next:
    add     $1, %rbx
    lea     (%r13,%rsi,8), %r13         # r13 += 8*nj (next row of tmp)
    lea     (%r14,%rcx,8), %r14         # r14 += 8*nl (next row of D)
    jmp     .Lp2_row
.Lp2_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    vzeroupper
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
