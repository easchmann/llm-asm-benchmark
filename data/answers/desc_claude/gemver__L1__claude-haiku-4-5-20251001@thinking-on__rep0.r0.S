.globl gemver
gemver:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    subq $0x100, %rsp
    
    # Save all arguments to local variables
    # Local variables (negative offsets from rbp):
    # -8: alpha (xmm0)
    # -16: beta (xmm1)
    # -24: n (rdi)
    # -32: A (rcx)
    # -40: u1 (r8)
    # -48: v1 (r9)
    # -56: u2 (from [rbp+16])
    # -64: v2 (from [rbp+24])
    # -72: w (from [rbp+32])
    # -80: x (from [rbp+40])
    # -88: y (from [rbp+48])
    # -96: z (from [rbp+56])
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movq %rdi, -24(%rbp)
    movq %rcx, -32(%rbp)
    movq %r8, -40(%rbp)
    movq %r9, -48(%rbp)
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)
    
    # ========== Part 1: Update A ==========
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    xorq %r10, %r10
.L_part1_i_loop:
    cmpq -24(%rbp), %r10
    jge .L_part1_i_end
    
    movq -40(%rbp), %r8
    movsd (%r8, %r10, 8), %xmm2
    
    movq -56(%rbp), %r9
    movsd (%r9, %r10, 8), %xmm3
    
    xorq %r11, %r11
.L_part1_j_loop:
    cmpq -24(%rbp), %r11
    jge .L_part1_j_end
    
    movq -48(%rbp), %rax
    movsd (%rax, %r11, 8), %xmm4
    
    movq -64(%rbp), %rax
    movsd (%rax, %r11, 8), %xmm5
    
    movq -24(%rbp), %rax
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
    cmpq -24(%rbp), %r10
    jge .L_part2_i_end
    
    pxor %xmm6, %xmm6
    
    xorq %r11, %r11
.L_part2_j_loop:
    cmpq -24(%rbp), %r11
    jge .L_part2_j_end
    
    movq -24(%rbp), %rax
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
    movsd -16(%rbp), %xmm5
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
    cmpq -24(%rbp), %r10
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
    cmpq -24(%rbp), %r10
    jge .L_part4_i_end
    
    pxor %xmm6, %xmm6
    
    xorq %r11, %r11
.L_part4_j_loop:
    cmpq -24(%rbp), %r11
    jge .L_part4_j_end
    
    movq -24(%rbp), %rax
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
    movsd -8(%rbp), %xmm5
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
