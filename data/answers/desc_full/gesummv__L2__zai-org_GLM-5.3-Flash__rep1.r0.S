# gesummv: y = alpha*A*x + beta*B*x
# GNU assembler, AT&T syntax, System V AMD64 calling convention.
#
# Args:  n   -> rdi        alpha -> xmm0
#        beta-> xmm1       A     -> rsi
#        B   -> rdx        tmp   -> rcx  (unused scratch; not needed)
#        x   -> r8         y     -> r9
#
# Strategy: for each row i, compute dot(row_i(A), x) and dot(row_i(B), x)
# with AVX (4 doubles per iteration, scalar tail), then
# y[i] = alpha*dotA + beta*dotB.

    .text
    .globl gesummv
    .p2align 4
gesummv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # r13 = n
    movq    %rdi, %r13

    # broadcast alpha and beta to both double lanes of xmm8 / xmm9
    vunpcklpd %xmm0, %xmm0, %xmm8
    vunpcklpd %xmm1, %xmm1, %xmm9

    # rcx = (n & ~3) * 8 : number of bytes per row covered by full 4-wide blocks
    movq    %rdi, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx

    # r11 = n * 8 : row stride in bytes
    movq    %rdi, %r11
    shlq    $3, %r11

    # r10 = row index i
    xorl    %r10d, %r10d

.Lrow:
    # r14 walks A row, rbx walks B row, r12 walks x
    movq    %rsi, %r14
    movq    %rdx, %rbx
    movq    %r8,  %r12
    leaq    (%rsi,%rcx), %r15      # end of full-block portion of A row

    vxorpd  %ymm3, %ymm3, %ymm3    # accA (4-wide partial dot products, A row)
    vxorpd  %ymm4, %ymm4, %ymm4    # accB (B row)

    # vector loop: 4 doubles at a time
.Linner:
    vmovupd (%r14), %ymm0          # A[i][j..j+3]
    vmovupd (%rbx), %ymm1          # B[i][j..j+3]
    vmovupd (%r12), %ymm2          # x[j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    addq    $32, %r14
    addq    $32, %rbx
    addq    $32, %r12
    cmpq    %r15, %r14
    jb      .Linner

    # scalar accumulators for the tail (n % 4 elements)
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    movq    %r13, %rax
    andl    $3, %eax
    jz      .Lnotail

.Ltail:
    vmovsd  (%r14), %xmm0          # A[i][j]
    vmovsd  (%rbx), %xmm1          # B[i][j]
    vmovsd  (%r12), %xmm2          # x[j]
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7
    addq    $8, %r14
    addq    $8, %rbx
    addq    $8, %r12
    decq    %rax
    jnz     .Ltail

.Lnotail:
    # horizontal sum of accA
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0 = dot(row_i(A), x) vector part

    # horizontal sum of accB
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1    # xmm1 = dot(row_i(B), x) vector part

    # add scalar tail contributions
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm1, %xmm1

    # y[i] = alpha*dotA + beta*dotB
    vmulsd  %xmm8, %xmm0, %xmm0
    vmulsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9

    # advance row bases
    addq    %r11, %rsi
    addq    %r11, %rdx
    incq    %r10
    cmpq    %r13, %r10
    jb      .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
