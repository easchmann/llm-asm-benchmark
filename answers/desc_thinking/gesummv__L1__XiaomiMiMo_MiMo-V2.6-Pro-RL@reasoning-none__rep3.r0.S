    .text
    .globl gesummv
    .type gesummv, @function

# System V ABI:
#   rdi: n
#   xmm0: alpha
#   xmm1: beta
#   rsi: A
#   rdx: B
#   rcx: tmp
#   r8:  x
#   r9:  y

gesummv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Explicitly save r9 (y) to memory if needed, or use a register that isn't clobbered.
    # Since we are pushing registers anyway, let's clean up usage:
    # r15: n
    # r14: tmp
    # r13: B
    # r12: A
    # rbx: x
    # rbp: y
    
    mov     %rdi, %r15
    mov     %rsi, %r12
    mov     %rdx, %r13
    mov     %rcx, %r14
    mov     %r8,  %rbx
    mov     %r9,  %rbp

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm8
    vbroadcastsd %xmm1, %ymm9

    xor     %rax, %rax          # i = 0

.Lrow_loop:
    cmp     %r15, %rax
    jge     .Ldone

    # Calculate row index i*n
    mov     %rax, %rdi
    imul    %r15, %rdi
    
    # Row pointers
    lea     (%r12, %rdi, 8), %r10   # A_row
    lea     (%r13, %rdi, 8), %r11   # B_row
    
    # Accumulators
    vpxor   %ymm0, %ymm0, %ymm0     # sumA
    vpxor   %ymm1, %ymm1, %ymm1     # sumB
    
    xor     %rcx, %rcx              # j = 0
    
    # Vector loop condition
    mov     %r15, %rdx
    sub     $3, %rdx
    jle     .Lvec_exit

.Lvec_loop:
    # Load 4 doubles
    vmovupd (%r10), %ymm2       # A[i][j..j+3]
    vmovupd (%r11), %ymm3       # B[i][j..j+3]
    
    lea     (%rbx, %rcx, 8), %rsi   # x_ptr
    vmovupd (%rsi), %ymm4       # x[j..j+3]
    
    # Multiply and accumulate
    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    
    # Advance
    add     $4, %rcx
    add     $32, %r10
    add     $32, %r11
    
    cmp     %rdx, %rcx
    jl      .Lvec_loop

.Lvec_exit:
    # Sum YMM registers down to scalars
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

.Lscalar_loop:
    cmp     %r15, %rcx
    jge     .Lcompute_result

    lea     (%rbx, %rcx, 8), %rsi
    vmovsd  (%rsi), %xmm2       # x[j]
    
    vmovsd  (%r10), %xmm3       # A[i][j]
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    
    vmovsd  (%r11), %xmm3       # B[i][j]
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    
    inc     %rcx
    add     $8, %r10
    add     $8, %r11
    jmp     .Lscalar_loop

.Lcompute_result:
    # tmp[i] = sumA
    vmovsd  %xmm0, (%r14)
    
    # Combine: alpha * sumA + beta * sumB
    vmulsd  %xmm8, %xmm0, %xmm2  # alpha * tmp[i]
    vmulsd  %xmm9, %xmm1, %xmm3  # beta * y_val
    vaddsd  %xmm3, %xmm2, %xmm2
    
    vmovsd  %xmm2, (%rbp)       # y[i]
    
    inc     %rax
    add     $8, %r14
    add     $8, %rbp
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
