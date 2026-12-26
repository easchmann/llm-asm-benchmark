# void mm2(long ni, long nj, long nk, long nl,
#           double alpha, double beta,
#           double *tmp, const double *A, const double *B,
#           const double *C, double *D)
#
# System V AMD64:
#   rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
#   stack args after return address: B=8(%rsp) C=16(%rsp) D=24(%rsp) on entry
#
# Frame: 6 pushes (48) + sub $32 => stack args now at
#   B=88(%rsp)  C=96(%rsp)  D=104(%rsp)
# Scratch broadcasts: 0(%rsp)=alpha, 8(%rsp)=beta, 16(%rsp)=s
#
# Only AVX1 (VEX) encodings are used: no AVX2 register-form vbroadcastsd;
# scalars are staged through stack slots and broadcast with the AVX1
# memory form vbroadcastsd m64, ymm.

    .text
    .globl mm2
    .type  mm2, @function
    .p2align 4
mm2:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    subq $32, %rsp

    # save integer args / pointers
    movq %rdi, %rbx                # rbx = ni
    movq %rsi, %r12                # r12 = nj
    movq %rdx, %r13                # r13 = nk (phase 1)
    movq %rcx, %r14                # r14 = nl
    movq 88(%rsp), %r10            # r10 = B
    # r8 = tmp, r9 = A (kept from entry)

    vmovsd %xmm0, (%rsp)           # stage alpha
    vbroadcastsd (%rsp), %ymm0     # ymm0 = alpha in all lanes
    vmovsd %xmm1, 8(%rsp)          # stage beta
    vbroadcastsd 8(%rsp), %ymm1    # ymm1 = beta in all lanes

# ---------------- PHASE 1 ----------------
# tmp row i (axis j, contiguous) is zeroed, then for each k:
#   s = alpha * A[i][k];  tmp_row[j] += s * B[k][j]  for all j
    movq %r12, %r15
    andq $-4, %r15
    shlq $3, %r15                  # r15 = (nj & ~3) * 8 (vector part length)
    leaq (%r12,%r12,8), %r11       # r11 = nj * 8 (full row length in bytes)

    movq %r9, %rax                 # rax = current A row
    movq %r8, %rcx                 # rcx = current tmp row
    vxorps %ymm7, %ymm7, %ymm7     # ymm7/xmm7 = 0.0
    xorl %ebp, %ebp                # i = 0
.Li1:
    # ---- zero tmp row i ----
    xorl %edi, %edi
.Lz1v:
    cmpq %r15, %rdi
    je .Lz1s
    vmovups %ymm7, (%rcx,%rdi)
    addq $32, %rdi
    jmp .Lz1v
.Lz1s:
    cmpq %r11, %rdi
    je .Lk1init
    vmovsd %xmm7, (%rcx,%rdi)
    addq $8, %rdi
    jmp .Lz1s

.Lk1init:
    movq %r10, %rsi                # rsi = current B row
    xorl %edx, %edx                # k = 0
.Lk1:
    cmpq %r13, %rdx
    je .Li1next
    vmulsd (%rax,%rdx,8), %xmm0, %xmm6   # xmm6 = alpha * A[i][k]
    vmovsd %xmm6, 16(%rsp)               # stage s
    vbroadcastsd 16(%rsp), %ymm6         # broadcast s (AVX1 memory form)
    xorl %edi, %edi
.Lj1v:
    cmpq %r15, %rdi
    je .Lj1s
    vmovups (%rsi,%rdi), %ymm3
    vmulpd %ymm6, %ymm3, %ymm3
    vmovups (%rcx,%rdi), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%rcx,%rdi)
    addq $32, %rdi
    jmp .Lj1v
.Lj1s:
    cmpq %r11, %rdi
    je .Lk1next
    vmulsd (%rsi,%rdi), %xmm6, %xmm3     # s * B[k][j]
    vaddsd (%rcx,%rdi), %xmm3, %xmm4     # tmp[j] + s*B[k][j]
    vmovsd %xmm4, (%rcx,%rdi)
    addq $8, %rdi
    jmp .Lj1s
.Lk1next:
    leaq (%rsi,%r12,8), %rsi             # advance to next B row
    incq %rdx
    jmp .Lk1
.Li1next:
    leaq (%rax,%r13,8), %rax             # advance to next A row
    leaq (%rcx,%r12,8), %rcx             # advance to next tmp row
    incq %rbp
    cmpq %rbx, %rbp
    jne .Li1

# ---------------- PHASE 2 ----------------
# D row i (axis j, contiguous): scale by beta, then for each k:
#   s = tmp[i][k];  D_row[j] += s * C[k][j]  for all j
    movq 96(%rsp), %r11            # r11 = C
    movq 104(%rsp), %r10           # r10 = D
    movq %r14, %r15
    andq $-4, %r15
    shlq $3, %r15                  # r15 = (nl & ~3) * 8
    leaq (%r14,%r14,8), %r13       # r13 = nl * 8 (full row length in bytes)

    movq %r8, %rax                 # rax = current tmp row
    movq %r10, %rcx                # rcx = current D row
    xorl %ebp, %ebp                # i = 0
.Li2:
    # ---- scale D row by beta ----
    xorl %edi, %edi
.Ls2v:
    cmpq %r15, %rdi
    je .Ls2s
    vmovups (%rcx,%rdi), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovups %ymm3, (%rcx,%rdi)
    addq $32, %rdi
    jmp .Ls2v
.Ls2s:
    cmpq %r13, %rdi
    je .Lk2init
    vmulsd (%rcx,%rdi), %xmm1, %xmm3
    vmovsd %xmm3, (%rcx,%rdi)
    addq $8, %rdi
    jmp .Ls2s

.Lk2init:
    movq %r11, %rsi                # rsi = current C row
    xorl %edx, %edx                # k = 0
.Lk2:
    cmpq %r12, %rdx
    je .Li2next
    vbroadcastsd (%rax,%rdx,8), %ymm6    # ymm6 = tmp[i][k] (AVX1 memory form)
    xorl %edi, %edi
.Lj2v:
    cmpq %r15, %rdi
    je .Lj2s
    vmovups (%rsi,%rdi), %ymm3
    vmulpd %ymm6, %ymm3, %ymm3
    vmovups (%rcx,%rdi), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%rcx,%rdi)
    addq $32, %rdi
    jmp .Lj2v
.Lj2s:
    cmpq %r13, %rdi
    je .Lk2next
    vmulsd (%rsi,%rdi), %xmm6, %xmm3     # s * C[k][j]
    vaddsd (%rcx,%rdi), %xmm3, %xmm4     # D[j] + s*C[k][j]
    vmovsd %xmm4, (%rcx,%rdi)
    addq $8, %rdi
    jmp .Lj2s
.Lk2next:
    leaq (%rsi,%r14,8), %rsi             # advance to next C row
    incq %rdx
    jmp .Lk2
.Li2next:
    leaq (%rax,%r12,8), %rax             # advance to next tmp row
    leaq (%rcx,%r14,8), %rcx             # advance to next D row
    incq %rbp
    cmpq %rbx, %rbp
    jne .Li2

    vzeroupper
    addq $32, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size mm2, . - mm2
