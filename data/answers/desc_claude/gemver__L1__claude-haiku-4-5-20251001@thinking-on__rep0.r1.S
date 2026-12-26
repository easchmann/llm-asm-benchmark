.globl gemver
gemver:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    subq $0x100, %rsp
    
    # Save all arguments to local variables
    # Local variables (negative offsets from rbp):
    # -8: n
    # -16: alpha
    # -24: beta
    # -32: A
    # -40: u1
    # -48: v1
    # -56: u2
    # -64: v2
    # -72: w
    # -80: x
    # -88: y
    # -96: z
    
    movq %rdi, -8(%rbp)
    movsd %xmm0, -16(%rbp)
    movsd %xmm1, -24(%rbp)
    movq %rsi, -32(%rbp)
    movq %rdx, -40(%rbp)
    movq %rcx, -48(%rbp)
    movq %r8, -56(%rbp)
    movq %r9, -64(%rbp)
    movq 16(%rbp), %rax
    movq %rax, -72(%rbp)
    movq 24(%rbp), %rax
    movq %rax, -80(%rbp)
    movq 32(%rbp), %rax
    movq %rax, -88(%rbp)
    movq 40(%rbp), %rax
    movq %rax, -96(%rbp)
    
    # ========== Part 1: Update A ==========
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    xorq %r10, %r10
.L_part1_i_loop:
    cmpq -8(%rbp), %r10
    jge .L_part1_i_end
    
    movq -40(%rbp), %r8
    movsd (%r8, %r10, 8), %xmm2
    
    movq -56(%rbp), %r9
    movsd (%r9, %r10, 8), %xmm3
    
    xorq %r11, %r11
.L_part1_j_loop:
    cmpq -8(%rbp), %r11
    jge .L_part1_j_end
    
    movq -48(%rbp), %rax
    movsd (%rax, %r11, 8), %xmm4
    
    movq -64(%rbp), %rax
    movsd (%rax, %r11, 8), %xmm5
    
    movq -8(%rbp), %rax
    imulq %r10, %rax
    addq %r11, %rax
    
    movq -32(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm6
    
    movsd %xmm2, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd %xmm6, (%rcx, %rax, 8)
    
    incq %r11
    jmp .L_part1_j_loop
    
.L_part1_j_end:
    incq %r10
    jmp .L_part1_i_loop
    
.L_part1_i_end:
    
    # ========== Part 2: Update x with beta term ==========
    # x[i] += beta * sum_j(A[j*n+i] * y[j])
    
    xorq %r10, %r10
.L_part2_i_loop:
    cmpq -8(%rbp), %r10
    jge .L_part2_i_end
    
    pxor %xmm6, %xmm6
    
    xorq %r11, %r11
.L_part2_j_loop:
    cmpq -8(%rbp), %r11
    jge .L_part2_j_end
    
    movq -8(%rbp), %rax
    imulq %r11, %rax
    addq %r10, %rax
    
    movq -32(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm7
    
    movq -88(%rbp), %r9
    movsd (%r9, %r11, 8), %xmm5
    
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    incq %r11
    jmp .L_part2_j_loop
    
.L_part2_j_end:
    movq -80(%rbp), %r9
    movsd (%r9, %r10, 8), %xmm7
    movsd -24(%rbp), %xmm5
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm7, (%r9, %r10, 8)
    
    incq %r10
    jmp .L_part2_i_loop
    
.L_part2_i_end:
    
    # ========== Part 3: Update x with z ==========
    # x[i] += z[i]
    
    xorq %r10, %r10
.L_part3_i_loop:
    cmpq -8(%rbp), %r10
    jge .L_part3_i_end
    
    movq -80(%rbp), %r9
    movsd (%r9, %r10, 8), %xmm6
    
    movq -96(%rbp), %r8
    movsd (%r8, %r10, 8), %xmm5
    
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r9, %r10, 8)
    
    incq %r10
    jmp .L_part3_i_loop
    
.L_part3_i_end:
    
    # ========== Part 4: Update w with alpha term ==========
    # w[i] += alpha * sum_j(A[i*n+j] * x[j])
    
    xorq %r10, %r10
.L_part4_i_loop:
    cmpq -8(%rbp), %r10
    jge .L_part4_i_end
    
    pxor %xmm6, %xmm6
    
    xorq %r11, %r11
.L_part4_j_loop:
    cmpq -8(%rbp), %r11
    jge .L_part4_j_end
    
    movq -8(%rbp), %rax
    imulq %r10, %rax
    addq %r11, %rax
    
    movq -32(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm7
    
    movq -80(%rbp), %r9
    movsd (%r9, %r11, 8), %xmm5
    
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    incq %r11
    jmp .L_part4_j_loop
    
.L_part4_j_end:
    movq -72(%rbp), %r9
    movsd (%r9, %r10, 8), %xmm7
    movsd -16(%rbp), %xmm5
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm7, (%r9, %r10, 8)
    
    incq %r10
    jmp .L_part4_i_loop
    
.L_part4_i_end:
    
    # Epilogue
    addq $0x100, %rsp
    popq %rbp
    retq
