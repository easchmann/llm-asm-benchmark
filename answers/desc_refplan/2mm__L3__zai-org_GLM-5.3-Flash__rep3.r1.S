# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes: tmp = alpha * A * B;  D = beta * D + tmp * C
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj, row-major.
# Note: all packed arithmetic uses the DOUBLE-precision forms (vmulpd/vaddpd).

    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Save callee-saved registers (48 bytes).
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Stack arguments (offsets shifted by 48 for the saved registers):
    # B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)
    mov 56(%rsp), %r10        # B
    mov 64(%rsp), %r11        # C
    mov %r9, %r12             # A (D is reloaded from the stack in phase 2)

    mov %rsi, %r9
    and $-4, %r9              # r9 = nj & -4

# ======================= Phase 1: tmp = alpha * A * B =======================
# rbx = i, r13 = tmp row i, r14 = A row i, rbp = k, r15 = B row k,
# rax = j, rsi = nj, rdx = nk, r8 = tmp, r12 = A, r10 = B,
# xmm0 = alpha, ymm2 = broadcast alpha*A[i][k], ymm4 = temp
    xor %ebx, %ebx            # i = 0
.Lp1row:
    # r13 = tmp + i * 8 * nj
    mov %rbx, %r13
    imul %rsi, %r13
    shl $3, %r13
    add %r8, %r13
    # r14 = A + i * 8 * nk
    mov %rbx, %r14
    imul %rdx, %r14
    shl $3, %r14
    add %r12, %r14
    # zero the current tmp row (length nj)
    vxorpd %ymm4, %ymm4, %ymm4
    xor %eax, %eax            # j = 0
.Lp1zv:
    cmp %r9, %rax             # vector part: j < nj & -4
    jae .Lp1zt
    vmovups %ymm4, (%r13,%rax,8)
    add $4, %rax
    jmp .Lp1zv
.Lp1zt:
    mov %r9, %rax             # scalar tail: j = nj & -4
.Lp1zs:
    cmp %rsi, %rax
    jae .Lp1kd
    vmovsd %xmm4, (%r13,%rax,8)
    inc %rax
    jmp .Lp1zs
.Lp1kd:
    xor %ebp, %ebp            # k = 0
.Lp1k:
    # r15 = B + k * 8 * nj
    mov %rbp, %r15
    imul %rsi, %r15
    shl $3, %r15
    add %r10, %r15
    # broadcast s = alpha * A[i][k]
    vmulsd (%r14,%rbp,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2
    xor %eax, %eax            # j = 0
.Lp1jv:
    cmp %r9, %rax             # vector part: j < nj & -4
    jae .Lp1jt
    vmovups (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd (%r13,%rax,8), %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rax,8)
    add $4, %rax
    jmp .Lp1jv
.Lp1jt:
    mov %r9, %rax             # scalar tail: j = nj & -4
.Lp1js:
    cmp %rsi, %rax
    jae .Lp1kend
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r13,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    inc %rax
    jmp .Lp1js
.Lp1kend:
    inc %rbp
    cmp %rdx, %rbp
    jb .Lp1k
    inc %rbx
    cmp %rdi, %rbx
    jb .Lp1row

# ======================= Phase 2: D = beta*D + tmp*C ========================
# rbx = i, r13 = D row i, r10 = tmp row i, rbp = j, r14 = C row j,
# rax = l, rcx = nl, r8 = tmp, r11 = C, r12 = D,
# xmm1 = beta, ymm3 = broadcast beta, ymm2 = broadcast tmp[i][j], ymm4 = temp
    mov 72(%rsp), %r12        # D
    mov %rcx, %r9
    and $-4, %r9              # r9 = nl & -4
    vbroadcastsd %xmm1, %ymm3 # broadcast beta
    xor %ebx, %ebx            # i = 0
.Lp2row:
    # r13 = D + i * 8 * nl
    mov %rbx, %r13
    imul %rcx, %r13
    shl $3, %r13
    add %r12, %r13
    # r10 = tmp + i * 8 * nj
    mov %rbx, %r10
    imul %rsi, %r10
    shl $3, %r10
    add %r8, %r10
    # scale the current D row by beta
    xor %eax, %eax            # l = 0
.Lp2sv:
    cmp %r9, %rax             # vector part: l < nl & -4
    jae .Lp2st
    vmovups (%r13,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rax,8)
    add $4, %rax
    jmp .Lp2sv
.Lp2st:
    mov %r9, %rax             # scalar tail: l = nl & -4
.Lp2ss:
    cmp %rcx, %rax
    jae .Lp2jd
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    inc %rax
    jmp .Lp2ss
.Lp2jd:
    xor %ebp, %ebp            # j = 0
.Lp2j:
    # r14 = C + j * 8 * nl
    mov %rbp, %r14
    imul %rcx, %r14
    shl $3, %r14
    add %r11, %r14
    vbroadcastsd (%r10,%rbp,8), %ymm2   # broadcast tmp[i][j]
    xor %eax, %eax            # l = 0
.Lp2lv:
    cmp %r9, %rax             # vector part: l < nl & -4
    jae .Lp2lt
    vmovups (%r14,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd (%r13,%rax,8), %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rax,8)
    add $4, %rax
    jmp .Lp2lv
.Lp2lt:
    mov %r9, %rax             # scalar tail: l = nl & -4
.Lp2ls:
    cmp %rcx, %rax
    jae .Lp2lend
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r13,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    inc %rax
    jmp .Lp2ls
.Lp2lend:
    inc %rbp
    cmp %rsi, %rbp
    jb .Lp2j
    inc %rbx
    cmp %rdi, %rbx
    jb .Lp2row

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm2, .-mm2
