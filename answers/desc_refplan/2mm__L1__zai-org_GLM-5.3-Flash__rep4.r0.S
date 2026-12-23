# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# tmp = alpha * A * B   (A: ni x nk, B: nk x nj, tmp: ni x nj)
# D   = beta * D + tmp * C   (C: nj x nl, D: ni x nl)
#
# System V: ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9,
#           alpha=xmm0, beta=xmm1, B/C/D on the stack.

    .text
    .globl mm2
    .p2align 4
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %r9,  %r14              # r14 = A base (current row of A)
    mov  56(%rsp), %r10          # r10 = B
    mov  64(%rsp), %r11          # r11 = C
    mov  72(%rsp), %r12          # r12 = D
    mov  %r8,  %r13              # r13 = current row of tmp

    mov  %rsi, %r9
    and  $-4, %r9                # r9 = nj & -4 (vector part limit, phase 1)

    xor  %ebx, %ebx              # i = 0

# ---------- Phase 1: tmp = alpha * A * B ----------
.Li1:
    vxorps %ymm4, %ymm4, %ymm4   # zero vector for clearing the tmp row

    # zero tmp[i][0..nj-1]
    xor  %eax, %eax
.Lzvec:
    cmp  %r9, %rax
    jae  .Lzsc
    vmovupd %ymm4, (%r13,%rax,8)
    add  $4, %rax
    jmp  .Lzvec
.Lzsc:
    cmp  %rsi, %rax
    jae  .Lzdone
    vmovsd %xmm4, (%r13,%rax,8)
    add  $1, %rax
    jmp  .Lzsc
.Lzdone:

    mov  %r10, %r15              # r15 = current row of B
    xor  %ebp, %ebp              # k = 0
.Lk:
    cmp  %rdx, %rbp              # k < nk ?
    jae  .Lkdone

    # s = alpha * A[i][k], broadcast to all lanes
    vmulsd (%r14,%rbp,8), %xmm0, %xmm5
    vbroadcastsd %xmm5, %ymm2

    # tmp[i][j..j+3] += s * B[k][j..j+3]
    xor  %eax, %eax
.Ljv:
    cmp  %r9, %rax
    jae  .Ljsc
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd (%r13,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    add  $4, %rax
    jmp  .Ljv
.Ljsc:
    cmp  %rsi, %rax
    jae  .Ljdone
    vmovsd (%r15,%rax,8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd (%r13,%rax,8), %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    add  $1, %rax
    jmp  .Ljsc
.Ljdone:
    lea  (%r15,%rsi,8), %r15     # next row of B
    add  $1, %rbp
    jmp  .Lk
.Lkdone:
    lea  (%r14,%rdx,8), %r14     # next row of A
    lea  (%r13,%rsi,8), %r13     # next row of tmp
    add  $1, %rbx
    cmp  %rdi, %rbx
    jb   .Li1

# ---------- Phase 2: D = beta * D + tmp * C ----------
    vbroadcastsd %xmm1, %ymm3    # ymm3 = beta broadcast

    mov  %r8,  %r13              # r13 = current row of tmp
    mov  %r12, %r14              # r14 = current row of D
    mov  %rcx, %r9
    and  $-4, %r9                # r9 = nl & -4 (vector part limit, phase 2)

    xor  %ebx, %ebx              # i = 0
.Li2:
    # scale D[i][0..nl-1] by beta
    xor  %eax, %eax
.Ldvec:
    cmp  %r9, %rax
    jae  .Ldsc
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add  $4, %rax
    jmp  .Ldvec
.Ldsc:
    cmp  %rcx, %rax
    jae  .Lddone
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    add  $1, %rax
    jmp  .Ldsc
.Lddone:

    mov  %r11, %r15              # r15 = current row of C
    xor  %ebp, %ebp              # j = 0
.Lj2:
    cmp  %rsi, %rbp              # j < nj ?
    jae  .Lj2done

    # t = tmp[i][j], broadcast to all lanes
    vmovsd (%r13,%rbp,8), %xmm5
    vbroadcastsd %xmm5, %ymm2

    # D[i][l..l+3] += t * C[j][l..l+3]
    xor  %eax, %eax
.Llv:
    cmp  %r9, %rax
    jae  .Llsc
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add  $4, %rax
    jmp  .Llv
.Llsc:
    cmp  %rcx, %rax
    jae  .Lldone
    vmovsd (%r14,%rax,8), %xmm4
    vmovsd (%r15,%rax,8), %xmm5
    vmulsd %xmm5, %xmm2, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    add  $1, %rax
    jmp  .Llsc
.Lldone:
    lea  (%r15,%rcx,8), %r15     # next row of C
    add  $1, %rbp
    jmp  .Lj2
.Lj2done:
    lea  (%r14,%rcx,8), %r14     # next row of D
    lea  (%r13,%rsi,8), %r13     # next row of tmp
    add  $1, %rbx
    cmp  %rdi, %rbx
    jb   .Li2

# ---------- epilogue ----------
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    vzeroupper
    ret
