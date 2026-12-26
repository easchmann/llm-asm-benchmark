    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A,
#          const double *B, const double *C, double *D)
#
# System V AMD64:
#   ni   -> rdi      nj -> rsi     nk -> rdx     nl -> rcx
#   alpha-> xmm0     beta -> xmm1  tmp-> r8      A  -> r9
#   B    -> 56(%rsp) C -> 64(%rsp) D -> 72(%rsp)  (after 6 pushes)
#
# Phase 1: tmp = alpha * A * B   (ni x nj)
# Phase 2: D    = beta * D + tmp * C   (ni x nl)
#
mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     56(%rsp), %r10          # r10 = B (base)
    mov     64(%rsp), %r11          # r11 = C (base)
    mov     72(%rsp), %r12          # r12 = D (base)

    mov     %r9,  %r14              # r14 = row i of A
    mov     %r8,  %r13              # r13 = row i of tmp
    mov     %r10, %r15              # r15 = row k of B
    mov     %rdi, %rbx              # rbx = i (counts down from ni)

# ---------------- Phase 1 : tmp = alpha * A * B ----------------
.Lp1_i:
    # ---- zero the current row of tmp (contents undefined) ----
    vxorps  %ymm4, %ymm4, %ymm4
    xor     %eax, %eax
    mov     %rsi, %r9
    and     $-4, %r9                # r9 = nj & -4
.Lz_vec:
    cmp     %r9, %rax
    jae     .Lz_tail
    vmovupd %ymm4, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lz_vec
.Lz_tail:
    cmp     %rsi, %rax
    jae     .Lz_done
    vmovsd  %xmm4, (%r13,%rax,8)
    inc     %rax
    jmp     .Lz_tail
.Lz_done:
    # ---- k loop: tmp[i,:] += (alpha*A[i][k]) * B[k,:] ----
    xor     %ebp, %ebp
.Lk_loop:
    cmp     %rdx, %rbp              # k < nk ?
    jae     .Lk_done
    vmulsd  (%r14,%rbp,8), %xmm0, %xmm5   # xmm5 = alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm2
    xor     %eax, %eax
    mov     %rsi, %r9
    and     $-4, %r9                # r9 = nj & -4
.Lj_vec:
    cmp     %r9, %rax
    jae     .Lj_tail
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  (%r15,%rax,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lj_vec
.Lj_tail:
    cmp     %rsi, %rax
    jae     .Lj_done
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%r15,%rax,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    inc     %rax
    jmp     .Lj_tail
.Lj_done:
    lea     (%r15,%rsi,8), %r15     # next row of B
    inc     %rbp
    jmp     .Lk_loop
.Lk_done:
    lea     (%r13,%rsi,8), %r13     # next row of tmp
    lea     (%r14,%rdx,8), %r14     # next row of A
    mov     %r10, %r15              # reset B row pointer
    dec     %rbx
    jnz     .Lp1_i

# ---------------- Phase 2 : D = beta * D + tmp * C ----------------
    mov     %r8,  %r13              # r13 = row i of tmp (restart)
    mov     %r12, %r14              # r14 = row i of D
    mov     %r11, %r15              # r15 = row j of C (reset for phase 2!)
    mov     %rdi, %rbx              # rbx = i = ni
    vbroadcastsd %xmm1, %ymm3      # ymm3 = beta broadcast

.Lp2_i:
    # ---- scale current row of D by beta ----
    xor     %eax, %eax
    mov     %rcx, %r9
    and     $-4, %r9                # r9 = nl & -4
.Ld_vec:
    cmp     %r9, %rax
    jae     .Ld_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4, %rax
    jmp     .Ld_vec
.Ld_tail:
    cmp     %rcx, %rax
    jae     .Ld_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    inc     %rax
    jmp     .Ld_tail
.Ld_done:
    # ---- j loop: D[i,:] += tmp[i][j] * C[j,:] ----
    xor     %ebp, %ebp
.Lj2_loop:
    cmp     %rsi, %rbp              # j < nj ?
    jae     .Lj2_done
    vbroadcastsd (%r13,%rbp,8), %ymm2
    xor     %eax, %eax
    mov     %rcx, %r9
    and     $-4, %r9                # r9 = nl & -4
.Ll_vec:
    cmp     %r9, %rax
    jae     .Ll_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  (%r15,%rax,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4, %rax
    jmp     .Ll_vec
.Ll_tail:
    cmp     %rcx, %rax
    jae     .Ll_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  (%r15,%rax,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    inc     %rax
    jmp     .Ll_tail
.Ll_done:
    lea     (%r15,%rcx,8), %r15     # next row of C
    inc     %rbp
    jmp     .Lj2_loop
.Lj2_done:
    lea     (%r14,%rcx,8), %r14     # next row of D
    lea     (%r13,%rsi,8), %r13     # next row of tmp
    mov     %r11, %r15              # reset C row pointer
    dec     %rbx
    jnz     .Lp2_i

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mm2, . - mm2
