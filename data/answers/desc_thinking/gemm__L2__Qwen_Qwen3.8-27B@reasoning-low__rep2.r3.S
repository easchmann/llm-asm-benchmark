    .text
    .globl gemm
    .type gemm, @function

gemm:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Save parameters
    mov  %rdi, %r12      # r12 = ni
    mov  %rsi, %r13      # r13 = nj
    mov  %rdx, %r14      # r14 = nk
    mov  %rcx, %r15      # r15 = C
    mov  %r8,  %rbp      # rbp = A
    mov  %r9,  %r10      # r10 = B

    # Save scalar alpha/beta on stack
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    # Broadcast alpha into ymm2
    vbroadcastsd 0(%rsp), %ymm2

    # Broadcast beta into ymm3
    vbroadcastsd 8(%rsp), %ymm3

    # Initialize row pointers
    mov  %rbp, %r11      # r11 = A row pointer
    mov  %r15, %r8       # r8  = C row pointer

    xor  %eax, %eax      # i = 0

.Li_loop:
    cmp  %rax, %r12
    jae  .Ldone_i

    xor  %ecx, %ecx      # j = 0

.Lj_loop:
    cmp  %rcx, %r13
    jae  .Ldone_j

    # remaining = nj - j
    mov  %r13, %rdx
    sub  %rcx, %rdx
    cmp  $4, %rdx
    jae  .Lvec4

    # ========== Scalar tail (1-3 columns) ==========
.Lscalar_loop:
    vxorpd   %xmm5, %xmm5, %xmm5
    mov      %r11, %rdx             # A row pointer (local)
    lea      (%r10, %rcx, 8), %rsi  # B + j*8
    mov      %r14, %r9              # k counter = nk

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
    cmp      %rcx, %r13
    jb       .Lscalar_loop

    jmp      .Ldone_j

    # ========== Vector path (4 columns) ==========
.Lvec4:
    vxorpd   %ymm4, %ymm4, %ymm4    # accumulator = 0
    mov      %r11, %rdx             # A row pointer
    lea      (%r10, %rcx, 8), %rsi  # B + j*8
    mov      %r14, %r9              # k counter = nk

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
    lea    (%r11, %r14, 8), %r11    # A row += nk*8
    lea    (%r8, %r13, 8), %r8      # C row += nj*8
    inc    %rax
    jmp    .Li_loop

.Ldone_i:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
