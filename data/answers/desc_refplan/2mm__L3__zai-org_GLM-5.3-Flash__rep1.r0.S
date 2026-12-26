# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Phase 1: tmp = alpha * (A * B)
# Phase 2: D = beta * D + tmp * C
#
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX / AVX2 (FMA3), no AVX-512.

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # B, C, D are stack arguments: 9th, 10th, 11th
    # after 48 bytes of pushes + return address they are at 56/64/72(%rsp)
    mov     56(%rsp), %r10          # B
    mov     64(%rsp), %r11          # C
    mov     72(%rsp), %r12          # D

    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = tmp, r9 = A
    mov     %r9,  %r14              # A row i pointer (advances 8*nk)
    mov     %rsi, %r9
    and     $-4,  %r9               # r9 = nj & -4 (vector limit, phase 1)
    mov     %r8,  %r13              # tmp row i pointer (advances 8*nj)
    xor     %ebx, %ebx              # i = 0

######################################
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
######################################
.Lp1_row:
    # zero row i of tmp (its contents are undefined)
    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %eax, %eax
.Lp1_zero_v:
    cmp     %r9,  %rax
    jae     .Lp1_zero_s
    vmovupd %ymm4, (%r13,%rax,8)
    add     $4,   %rax
    jmp     .Lp1_zero_v
.Lp1_zero_s:
    cmp     %rsi, %rax
    jae     .Lp1_k_init
    vmovsd  %xmm4, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp1_zero_s

.Lp1_k_init:
    xor     %ebp, %ebp              # k = 0
    mov     %r10, %r15              # B row k pointer (advances 8*nj)
.Lp1_k:
    cmp     %rdx, %rbp
    jae     .Lp1_row_end
    # s = alpha * A[i][k], broadcast
    vmulsd  (%r14,%rbp,8), %xmm0, %xmm5
    vbroadcastsd %xmm5, %ymm2
    xor     %eax, %eax
.Lp1_j_v:
    cmp     %r9,  %rax
    jae     .Lp1_j_s
    vmovupd (%r13,%rax,8), %ymm4
    vfmadd231pd (%r15,%rax,8), %ymm2, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    add     $4,   %rax
    jmp     .Lp1_j_v
.Lp1_j_s:
    cmp     %rsi, %rax
    jae     .Lp1_k_next
    vmovsd  (%r13,%rax,8), %xmm4
    vfmadd231sd (%r15,%rax,8), %xmm2, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp1_j_s
.Lp1_k_next:
    lea     (%r15,%rsi,8), %r15
    inc     %rbp
    jmp     .Lp1_k

.Lp1_row_end:
    lea     (%r13,%rsi,8), %r13     # next row of tmp
    lea     (%r14,%rdx,8), %r14     # next row of A
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp1_row

######################################
# Phase 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
######################################
    mov     %rcx, %r9
    and     $-4,  %r9               # r9 = nl & -4 (vector limit, phase 2)
    vbroadcastsd %xmm1, %ymm3       # beta broadcast
    mov     %r8,  %r13              # tmp row i pointer (advances 8*nj)
    mov     %r12, %r14              # D row i pointer (advances 8*nl)
    xor     %ebx, %ebx              # i = 0

.Lp2_row:
    # scale row of D by beta
    xor     %eax, %eax
.Lp2_sc_v:
    cmp     %r9,  %rax
    jae     .Lp2_sc_s
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4,   %rax
    jmp     .Lp2_sc_v
.Lp2_sc_s:
    cmp     %rcx, %rax
    jae     .Lp2_j_init
    vmovsd  (%r14,%rax,8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    inc     %rax
    jmp     .Lp2_sc_s

.Lp2_j_init:
    xor     %ebp, %ebp              # j = 0
    mov     %r11, %r15              # C row j pointer (advances 8*nl)
.Lp2_j:
    cmp     %rsi, %rbp
    jae     .Lp2_row_end
    vbroadcastsd (%r13,%rbp,8), %ymm2   # broadcast tmp[i][j]
    xor     %eax, %eax
.Lp2_l_v:
    cmp     %r9,  %rax
    jae     .Lp2_l_s
    vmovupd (%r14,%rax,8), %ymm4
    vfmadd231pd (%r15,%rax,8), %ymm2, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4,   %rax
    jmp     .Lp2_l_v
.Lp2_l_s:
    cmp     %rcx, %rax
    jae     .Lp2_j_next
    vmovsd  (%r14,%rax,8), %xmm5
    vfmadd231sd (%r15,%rax,8), %xmm2, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    inc     %rax
    jmp     .Lp2_l_s
.Lp2_j_next:
    lea     (%r15,%rcx,8), %r15
    inc     %rbp
    jmp     .Lp2_j

.Lp2_row_end:
    lea     (%r13,%rsi,8), %r13     # next row of tmp
    lea     (%r14,%rcx,8), %r14     # next row of D
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp2_row

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size   mm2, . - mm2
