.section .text
.globl gemver
.type gemver, @function

# gemver(long n, double alpha, double beta, double *A, const double *u1,
#        const double *v1, const double *u2, const double *v2,
#        double *w, double *x, const double *y, const double *z)
#
# System V AMD64 ABI:
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = u1
# rcx = v1
# r8  = u2
# r9  = v2
# [rsp+8] = w
# [rsp+16] = x
# [rsp+24] = y
# [rsp+32] = z

gemver:
    # Save callee-saved registers: rbx, rbp, r12, r13, r14, r15
    # Also save r10 (we'll use it as v2 pointer)
    # We need 8-byte stack alignment. Entry: rsp is 8 mod 16.
    # We push 7 registers (rbx, rbp, r12, r13, r14, r15, r10) -> 56 bytes
    # 8 + 56 = 64 bytes. 64 mod 16 = 0. So stack is aligned.
    
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    
    # Save arguments to callee-saved registers
    # n    -> rbx
    # A    -> r12
    # u1   -> r13
    # v1   -> r14
    # u2   -> r15
    # v2   -> r10
    # alpha -> xmm10
    # beta  -> xmm11
    
    movsd   %xmm0, %xmm10        # xmm10 = alpha
    movsd   %xmm1, %xmm11        # xmm11 = beta
    
    movq    %rdi, %rbx           # rbx = n
    movq    %rsi, %r12           # r12 = A
    movq    %rdx, %r13           # r13 = u1
    movq    %rcx, %r14           # r14 = v1
    movq    %r8,  %r15           # r15 = u2
    movq    %r9,  %r10           # r10 = v2
    
    # Get w, x, y, z from stack
    # Entry rsp = S
    # After 7 pushes: rsp = S - 56
    # Original [rsp+8] (w) is at S+8. Now S+8 = (S-56) + 64
    # Original [rsp+16] (x) is at S+16. Now S+16 = (S-56) + 72
    # Original [rsp+24] (y) is at S+24. Now S+24 = (S-56) + 80
    # Original [rsp+32] (z) is at S+32. Now S+32 = (S-56) + 88
    
    movq    64(%rsp), %r11       # r11 = w
    movq    72(%rsp), %r8        # r8 = x
    movq    80(%rsp), %r9        # r9 = y
    movq    88(%rsp), %rbp       # rbp = z
    
    testq   %rbx, %rbx
    je      .Ldone

    # ===== Phase 1 =====
    # for i = 0; i < n; i++
    #   u1i = u1[i], u2i = u2[i]
    #   for j = 0; j < n; j++
    #     A[i*n+j] += u1i*v1[j] + u2i*v2[j]
    
    movq    $0, %rax           # i = 0
.Lp1_i:
    cmpq    %rbx, %rax
    jge     .Lp1_done
    
    # Load u1[i] and u2[i]
    movsd   (%r13, %rax, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    movsd   (%r15, %rax, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    
    # row_ptr = A + i * n * 8
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx    # rdx = A + i*n*8
    
    movq    $0, %rcx           # j = 0
.Lp1_j_vec:
    cmpq    %rbx, %rcx
    jge     .Lp1_j_scalar
    
    vmovupd (%r14, %rcx, 8), %ymm4   # v1
    vmovupd (%r10, %rcx, 8), %ymm5   # v2
    vmovupd (%rdx, %rcx, 8), %ymm6   # A row segment
    
    vmulpd  %ymm2, %ymm4, %ymm4      # u1[i] * v1
    vmulpd  %ymm3, %ymm5, %ymm5      # u2[i] * v2
    vaddpd  %ymm4, %ymm5, %ymm4      # sum
    vaddpd  %ymm4, %ymm6, %ymm6      # A += sum
    vmovupd %ymm6, (%rdx, %rcx, 8)
    
    addq    $4, %rcx
    jmp     .Lp1_j_vec

.Lp1_j_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp1_next_i
    
    movq    $0, %r11           # Use r11 as temp for k (remainder index)
.Lp1_j_scalar_loop:
    cmpq    %rcx, %r11
    jge     .Lp1_next_i
    
    # j = (n - n%4) + r11
    # We need the actual j index.
    # Let's store n%4 in a register. We already have it in rcx? No, rcx was modified.
    # Let's recompute.
    movq    %rbx, %r8
    andq    $3, %r8            # r8 = n%4
    # j = rbx - r8 + r11
    leaq    (%rbx, %r11), %r9
    subq    %r8, %r9           # r9 = j
    
    movsd   (%r14, %r9, 8), %xmm4   # v1[j]
    vmulsd  %xmm2, %xmm4, %xmm4      # u1[i] * v1[j]
    movsd   (%r10, %r9, 8), %xmm5   # v2[j]
    vmulsd  %xmm3, %xmm5, %xmm5      # u2[i] * v2[j]
    vaddsd  %xmm5, %xmm4, %xmm4      # sum
    
    # A[i*n+j] += sum
    movsd   (%rdx, %r9, 8), %xmm6   # Load A
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovupd %xmm6, (%rdx, %r9, 8)   # Store A
    
    addq    $1, %r11
    jmp     .Lp1_j_scalar_loop

.Lp1_next_i:
    addq    $1, %rax
    jmp     .Lp1_i

.Lp1_done:
    # ===== Phase 2 =====
    # for j = 0; j < n; j++
    #   yj = y[j]
    #   factor = beta * yj
    #   for i = 0; i < n; i++
    #     x[i] += factor * A[j*n+i]
    
    # r9 = y
    # r8 = x
    # r12 = A
    # xmm11 = beta
    
    movq    $0, %rax          # j = 0
.Lp2_j:
    cmpq    %rbx, %rax
    jge     .Lp2_done
    
    movsd   (%r9, %rax, 8), %xmm2  # y[j]
    vmulsd  %xmm11, %xmm2, %xmm2   # beta * y[j]
    vbroadcastsd %xmm2, %ymm2      # factor
    
    # row_ptr = A + j * n * 8
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx
    
    movq    $0, %rcx          # i = 0
.Lp2_i_vec:
    cmpq    %rbx, %rcx
    jge     .Lp2_i_scalar
    
    vmovupd (%rdx, %rcx, 8), %ymm3   # A[j*n+i..i+3]
    vmovupd (%r8, %rcx, 8), %ymm4    # x[i..i+3]
    
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8, %rcx, 8)
    
    addq    $4, %rcx
    jmp     .Lp2_i_vec
    
.Lp2_i_scalar:
    movq    %rbx, %r11
    andq    $3, %r11
    jz      .Lp2_next_j
    
    movq    $0, %rcx
.Lp2_i_scalar_loop:
    cmpq    %r11, %rcx
    jge     .Lp2_next_j
    
    # i = n - n%4 + rcx
    movq    %rbx, %r9
    andq    $3, %r9            # r9 = n%4
    leaq    (%rbx, %rcx), %r10
    subq    %r9, %r10          # r10 = i index
    
    movsd   (%rdx, %r10, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    movsd   (%r8, %r10, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovupd %xmm4, (%r8, %r10, 8)
    
    addq    $1, %rcx
    jmp     .Lp2_i_scalar_loop

.Lp2_next_j:
    addq    $1, %rax
    jmp     .Lp2_j

.Lp2_done:
    # ===== Phase 3 =====
    # for i = 0; i < n; i++
    #   x[i] += z[i]
    
    # r8 = x, rbp = z
    movq    $0, %rax          # i = 0
.Lp3_vec:
    cmpq    %rbx, %rax
    jge     .Lp3_scalar
    
    vmovupd (%r8, %rax, 8), %ymm0   # x
    vmovupd (%rbp, %rax, 8), %ymm1  # z
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %rax, 8)
    
    addq    $4, %rax
    jmp     .Lp3_vec
    
.Lp3_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp3_done
    
    movq    $0, %rax
.Lp3_scalar_loop:
    cmpq    %rcx, %rax
    jge     .Lp3_done
    
    # i = n - n%4 + rax
    movq    %rbx, %r11
    andq    $3, %r11         # r11 = n%4
    leaq    (%rbx, %rax), %r10
    subq    %r11, %r10       # r10 = i index
    
    movsd   (%r8, %r10, 8), %xmm0
    movsd   (%rbp, %r10, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%r8, %r10, 8)
    
    addq    $1, %rax
    jmp     .Lp3_scalar_loop

.Lp3_done:
    # ===== Phase 4 =====
    # for i = 0; i < n; i++
    #   acc = 0
    #   for j = 0; j < n; j++
    #     acc += A[i*n+j] * x[j]
    #   w[i] += alpha * acc
    
    # r11 = w, r8 = x, r12 = A, xmm10 = alpha
    movq    $0, %rax          # i = 0
.Lp4_i:
    cmpq    %rbx, %rax
    jge     .Lp4_done
    
    # row_ptr = A + i * n * 8
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx
    
    vpxor   %ymm1, %ymm1, %ymm1  # acc = 0
    
    movq    $0, %rcx          # j = 0
.Lp4_j_vec:
    cmpq    %rbx, %rcx
    jge     .Lp4_j_scalar
    
    vmovupd (%rdx, %rcx, 8), %ymm2
    vmovupd (%r8, %rcx, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    
    addq    $4, %rcx
    jmp     .Lp4_j_vec
    
.Lp4_j_scalar:
    movq    %rbx, %r11
    andq    $3, %r11
    jz      .Lp4_reduce
    
    movq    $0, %rcx
.Lp4_j_scalar_loop:
    cmpq    %r11, %rcx
    jge     .Lp4_reduce
    
    # j = n - n%4 + rcx
    movq    %rbx, %r9
    andq    $3, %r9            # r9 = n%4
    leaq    (%rbx, %rcx), %r10
    subq    %r9, %r10          # r10 = j index
    
    movsd   (%rdx, %r10, 8), %xmm2
    movsd   (%r8, %r10, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    
    addq    $1, %rcx
    jmp     .Lp4_j_scalar_loop

.Lp4_reduce:
    # Reduce ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1     # Low 128 bits: [d0+d2, d1+d3]
    movhlps %xmm1, %xmm2            # xmm2 = d1+d3
    vaddsd  %xmm2, %xmm1, %xmm1     # xmm1 = sum
    
    # w[i] += alpha * sum
    vmulsd  %xmm10, %xmm1, %xmm1    # alpha * sum
    movsd   (%r11, %rax, 8), %xmm2    # w[i]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r11, %rax, 8)
    
    addq    $1, %rax
    jmp     .Lp4_i

.Lp4_done:
.Ldone:
    vzeroupper
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
