    .text
    .globl gemm
    .type gemm, @function

gemm:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp

    # Parameters (System V AMD64 ABI):
    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B, xmm0=alpha, xmm1=beta

    mov  %rdi, %r12          # r12 = ni
    mov  %rsi, %r13          # r13 = nj
    mov  %rdx, %r14          # r14 = nk
    mov  %rcx, %r15          # r15 = C
    mov  %r8,  %rbp          # rbp = A
    mov  %r9,  %r11          # r11 = B

    movsd %xmm0, 0(%rsp)     # alpha on stack
    movsd %xmm1, 8(%rsp)     # beta on stack

    # Broadcast alpha and beta
    vbroadcastsd 0(%rsp), %ymm2   # ymm2 = alpha
    vbroadcastsd 8(%rsp), %ymm3   # ymm3 = beta

    # Initialize row pointers
    mov  %rbp, %r10          # r10 = A row pointer
    mov  %r15, %r8           # r8  = C row pointer

    xor  %eax, %eax          # i = 0

.Li_loop:
    cmp  %r12, %rax          # rax - r12
    jae  .Ldone_i            # exit if i >= ni

    xor  %ecx, %ecx          # j = 0

.Lj_loop:
    cmp  %r13, %rcx          # rcx - r13
    jae  .Ldone_j            # exit if j >= nj

    # remaining columns = nj - j
    mov  %r13, %rdx
    sub  %rcx, %rdx
    cmp  $4, %rdx
    jae  .Lvec4

    # ========== Scalar tail (1-3 columns) ==========
.Lscalar_loop:
    vxorpd   %xmm5, %xmm5, %xmm5
    mov      %r10, %rdx              # A row pointer (local)
    lea      (%r11, %rcx, 8), %rsi  # B + j*8 -> &B[0][j]
    mov      %r14, %r9               # k counter = nk

.Lscalar_k:
    movsd    (%rdx), %xmm4
    vmulsd   (%rsi), %xmm4, %xmm4
    vaddsd   %xmm4, %xmm5, %xmm5
    addq     $8, %rdx
    lea      (%rsi, %r13, 8), %rsi
    dec      %r9
    jnz      .Lscalar_k

    # C[i][j] = alpha * sum + beta * C[i][j]
    lea      (%r8, %rcx, 8), %rdx
    movsd    0(%rsp), %xmm6
    vmulsd   %xmm6, %xmm5, %xmm5
    movsd    8(%rsp), %xmm6
    vmulsd   (%rdx), %xmm6, %xmm4
    vaddsd   %xmm4, %xmm5, %xmm5
    movsd    %xmm5, (%rdx)

    inc      %rcx
    cmp      %r13, %rcx
    jb       .Lscalar_loop

    jmp      .Ldone_j

    # ========== Vector path (4 columns) ==========
.Lvec4:
    vxorpd   %ymm4, %ymm4, %ymm4
    mov      %r10, %rdx
    lea      (%r11, %rcx, 8), %rsi
    mov      %r14, %r9

.Lvec_k:
    vbroadcastsd (%rdx), %ymm5
    vmulpd     (%rsi), %ymm5, %ymm5
    vaddpd     %ymm5, %ymm4, %ymm4
    addq       $8, %rdx
    lea        (%rsi, %r13, 8), %rsi
    dec        %r9
    jnz        .Lvec_k

    # C[i][j..j+3] = alpha * acc + beta * C[i][j..j+3]
    lea        (%r8, %rcx, 8), %rdx
    vmulpd     %ymm2, %ymm4, %ymm4
    vmulpd     (%rdx), %ymm3, %ymm5
    vaddpd     %ymm5, %ymm4, %ymm4
    vmovupd    %ymm4, (%rdx)

    addq       $4, %rcx
    jmp        .Lj_loop

.Ldone_j:
    # Advance to next row
    lea    (%r10, %r14, 8), %r10    # A row += nk*8
    lea    (%r8, %r13, 8), %r8      # C row += nj*8
    inc    %rax
    jmp    .Li_loop

.Ldone_i:
    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
