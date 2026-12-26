# heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# t step does:
#   B[i,j,k] = A[i,j,k] + 0.125*( sum_{6 nbrs} A[i',j',k'] - 6*A[i,j,k] )
#   A[i,j,k] = B[i,j,k] + 0.125*( sum_{6 nbrs} B[i',j',k'] - 6*B[i,j,k] )
# Only interior 1 <= i,j,k <= n-2 is written.

    .globl  heat3d
    .text
    .p2align 4

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $1, %rdi
    jl      .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %r15          # tsteps
    movq    %rsi, %r14          # n
    movq    %rdx, %r13          # A base
    movq    %rcx, %r12          # B base

    movq    %rsi, %rbp
    shlq    $3, %rbp            # rbp = n*8   (row stride along j)

    movq    %rsi, %rbx
    imulq   %rsi, %rbx
    shlq    $3, %rbx            # rbx = n*n*8 (plane stride along i)

.Ltloop:
    movq    %r13, %rsi          # src = A
    movq    %r12, %rdi          # dst = B
    call    .Lpass

    movq    %r12, %rsi          # src = B
    movq    %r13, %rdi          # dst = A
    call    .Lpass

    decq    %r15
    jg      .Ltloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    # -------------------------------------------------------------
    # .Lpass(src_base=%rsi, dst_base=%rdi)
    # Inputs (read-only, callee-saved so preserved by us):
    #   %r14 = n
    #   %rbp = row stride  (n*8)
    #   %rbx = plane stride (n*n*8)
    # Preserves all callee-saved registers (rbx, rbp, r12..r15).
    .p2align 4
.Lpass:
    pushq   %r12
    pushq   %r13
    pushq   %rsi            # [rsp+8] = src_base
    pushq   %rdi            # [rsp+0] = dst_base

    movq    %r14, %r10
    addq    $-2, %r10       # r10 = n-2  (last interior index)

    movq    $1, %r12        # i = 1

.Lpass_i:
    movq    $1, %r13        # j = 1

.Lpass_j:
    # offset = i*plane_stride + j*row_stride
    movq    %r12, %rax
    imulq   %rbx, %rax
    movq    %r13, %rdx
    imulq   %rbp, %rdx
    addq    %rdx, %rax

    # c   = src[i,j,1]
    movq    8(%rsp), %rsi
    leaq    8(%rsi,%rax), %rsi

    # ip = c + plane stride  (src[i+1,j,k])
    movq    %rsi, %r8
    addq    %rbx, %r8
    # im = c - plane stride  (src[i-1,j,k])
    movq    %rsi, %r9
    subq    %rbx, %r9
    # jp = c + row stride    (src[i,j+1,k])
    movq    %rsi, %rcx
    addq    %rbp, %rcx
    # jm = c - row stride    (src[i,j-1,k])
    movq    %rsi, %rdx
    subq    %rbp, %rdx

    # d = dst[i,j,1]
    movq    (%rsp), %rdi
    leaq    8(%rdi,%rax), %rdi

    movq    %r10, %r11      # k count = n-2

.Lpass_k:
    vmovsd  (%rsi), %xmm0       # center
    vmovsd  8(%rsi), %xmm1      # k+1
    vmovsd  -8(%rsi), %xmm2     # k-1
    vmovsd  (%r8),  %xmm3       # i+1
    vmovsd  (%r9),  %xmm4       # i-1
    vmovsd  (%rcx), %xmm5       # j+1
    vmovsd  (%rdx), %xmm6       # j-1

    vaddsd  %xmm3, %xmm4, %xmm3 # i+1 + i-1
    vaddsd  %xmm5, %xmm6, %xmm5 # j+1 + j-1
    vaddsd  %xmm1, %xmm2, %xmm1 # k+1 + k-1
    vaddsd  %xmm3, %xmm5, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3 # xmm3 = sum(6 neighbours)

    vmovsd  .Lneg6(%rip), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4 # -6*center
    vaddsd  %xmm4, %xmm3, %xmm3 # xmm3 = D_i + D_j + D_k

    vmulsd  .Leighth(%rip), %xmm3, %xmm3  # 0.125 * D
    vaddsd  %xmm3, %xmm0, %xmm0           # center + 0.125*D

    vmovsd  %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rdi
    decq    %r11
    jg      .Lpass_k

    incq    %r13
    cmpq    %r10, %r13
    jle     .Lpass_j

    incq    %r12
    cmpq    %r10, %r12
    jle     .Lpass_i

    popq    %rdi
    popq    %rsi
    popq    %r13
    popq    %r12
    ret

    .section .rodata
    .p2align 3
.Lneg6:
    .double -6.0
.Leighth:
    .double 0.125
