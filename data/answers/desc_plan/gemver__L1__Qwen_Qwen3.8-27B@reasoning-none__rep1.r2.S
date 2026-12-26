	.text
	.globl gemver
	.p2align 4

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 * System V ABI:
 *   %rdi  = n
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %rcx  = A
 *   %r8   = u1
 *   %r9   = v1
 *   stack: u2, v2, w, x, y, z
 */

gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    # 7 pushes = 56 bytes
    
    # Load arguments
    movq    %rdi, %r12          # r12 = n
    movsd   %xmm0, -16(%rsp)    # save alpha
    movsd   %xmm1, -24(%rsp)    # save beta
    
    movq    %rcx, %r13          # r13 = A
    movq    %r8,  %r14          # r14 = u1
    movq    %r9,  %r15          # r15 = v1
    
    # Stack args are at rsp + 64 + offset
    # u2: 8+64=72, v2: 16+64=80, w: 24+64=88, x: 32+64=96, y: 40+64=104, z: 48+64=112
    movq    72(%rsp), %r10      # r10 = u2
    movq    80(%rsp), %r11      # r11 = v2
    movq    88(%rsp), %rbx      # rbx = w
    movq    96(%rsp), %rcx      # rcx = x
    movq    104(%rsp), %rsi     # rsi = y
    movq    112(%rsp), %rdx     # rdx = z

    # ==========================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ==========================================
    movq    $0, %rax            # i

.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_done

    movsd   (%r14, %rax, 8), %xmm0
    movsd   (%r10, %rax, 8), %xmm1
    vbroadcastsd (%r14, %rax, 8), %ymm0
    vbroadcastsd (%r10, %rax, 8), %ymm1

    movq    %r12, %r8
    mulq    %rax, %r8
    leaq    (%r13, %r8, 8), %r8

    movq    $0, %r9             # j

.Lp1_j_vec:
    movq    %r12, %rax
    subq    %r9, %rax
    cmpq    $8, %rax
    jl      .Lp1_j_tail

    vmovapd (%r15, %r9, 8), %ymm2
    vmovapd (%r11, %r9, 8), %ymm3

    vmulpd  %ymm2, %ymm0, %ymm4
    vmulpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovapd (%r8, %r9, 8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovapd %ymm6, (%r8, %r9, 8)

    addq    $8, %r9
    jmp     .Lp1_j_vec

.Lp1_j_tail:
.Lp1_j_scalar:
    cmpq    %r12, %r9
    jge     .Lp1_next_i

    movsd   (%r15, %r9, 8), %xmm2
    movsd   (%r11, %r9, 8), %xmm3
    mulsd   %xmm2, %xmm0, %xmm4
    mulsd   %xmm3, %xmm1, %xmm5
    addsd   %xmm5, %xmm4, %xmm4

    movsd   (%r8, %r9, 8), %xmm6
    addsd   %xmm4, %xmm6, %xmm6
    movsd   %xmm6, (%r8, %r9, 8)

    addq    $1, %r9
    jmp     .Lp1_j_scalar

.Lp1_next_i:
    addq    $1, %rax
    jmp     .Lp1_i

.Lp1_done:

    # ==========================================
    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ==========================================
    # Load beta into ymm0 for broadcast use in inner loop? 
    # We will load y[j] into ymm1 and multiply.
    # We need beta. Let's keep beta in ymm0.
    movsd   -24(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0    # ymm0 = beta

    movq    $0, %rax            # j

.Lp2_j:
    cmpq    %r12, %rax
    jge     .Lp2_done

    movsd   (%rsi, %rax, 8), %xmm1
    vbroadcastsd (%rsi, %rax, 8), %ymm1 # ymm1 = y[j]

    movq    %r12, %r8
    mulq    %rax, %r8
    leaq    (%r13, %r8, 8), %r8 # r8 = &A[j][0]

    movq    $0, %r9             # i

.Lp2_i_vec:
    movq    %r12, %rax
    subq    %r9, %rax
    cmpq    $8, %rax
    jl      .Lp2_i_tail

    vmovapd (%r8, %r9, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2 # A[j][i..] * y[j]
    vmulpd  %ymm0, %ymm2, %ymm2 # * beta
    
    vmovapd (%rcx, %r9, 8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovapd %ymm3, (%rcx, %r9, 8)

    addq    $8, %r9
    jmp     .Lp2_i_vec

.Lp2_i_tail:
.Lp2_i_scalar:
    cmpq    %r12, %r9
    jge     .Lp2_next_j

    movsd   (%r8, %r9, 8), %xmm2
    mulsd   %xmm1, %xmm2, %xmm2
    mulsd   %xmm0, %xmm2, %xmm2
    
    movsd   (%rcx, %r9, 8), %xmm3
    addsd   %xmm2, %xmm3, %xmm3
    movsd   %xmm3, (%rcx, %r9, 8)

    addq    $1, %r9
    jmp     .Lp2_i_scalar

.Lp2_next_j:
    addq    $1, %rax
    jmp     .Lp2_j

.Lp2_done:

    # ==========================================
    # Phase 3: x[i] += z[i]
    # ==========================================
    movq    $0, %rax            # i

.Lp3_loop:
    cmpq    %r12, %rax
    jge     .Lp3_done
    
    movq    %r12, %r11
    subq    %rax, %r11
    cmpq    $8, %r11
    jl      .Lp3_tail
    
    vmovapd (%rcx, %rax, 8), %ymm0
    vmovapd (%rdx, %rax, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovapd %ymm0, (%rcx, %rax, 8)
    
    addq    $8, %rax
    jmp     .Lp3_loop

.Lp3_tail:
.Lp3_scalar:
    cmpq    %r12, %rax
    jge     .Lp3_done
    
    movsd   (%rcx, %rax, 8), %xmm0
    movsd   (%rdx, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%rcx, %rax, 8)
    
    addq    $1, %rax
    jmp     .Lp3_scalar

.Lp3_done:

    # ==========================================
    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ==========================================
    movsd   -16(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha

    movq    $0, %rax            # i

.Lp4_i:
    cmpq    %r12, %rax
    jge     .Lp4_done

    movq    %r12, %r8
    mulq    %rax, %r8
    leaq    (%r13, %r8, 8), %r8

    vzeroall %ymm1              # acc
    vzeroall %xmm4              # tail_acc
    
    movq    $0, %r9             # j

.Lp4_j_vec:
    movq    %r12, %rax
    subq    %r9, %rax
    cmpq    $8, %rax
    jl      .Lp4_j_tail

    vmovapd (%r8, %r9, 8), %ymm2
    vmovapd (%rcx, %r9, 8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    
    addq    $8, %r9
    jmp     .Lp4_j_vec

.Lp4_j_tail:
.Lp4_j_scalar:
    cmpq    %r12, %r9
    jge     .Lp4_next_i
    
    movsd   (%r8, %r9, 8), %xmm2
    movsd   (%rcx, %r9, 8), %xmm3
    mulsd   %xmm3, %xmm2, %xmm2
    addsd   %xmm2, %xmm4, %xmm4
    
    addq    $1, %r9
    jmp     .Lp4_j_scalar

.Lp4_next_i:
    # Horizontal sum of ymm1
    # ymm1: [a, b, c, d, e, f, g, h]
    # [a+c, b+d, e+g, f+h] -> vhaddpd
    # [a+c+b+d, e+g+f+h]   -> vhaddpd
    # [a+b+c+d, e+f+g+h]   -> vshufpd + vaddpd
    
    vhaddpd %ymm1, %ymm1, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vshufpd $1, %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    # Now ymm2[0] has sum of all 8
    
    # Add tail sum
    addsd   %xmm4, %xmm2, %xmm2
    # Wait, addsd works on xmm, so it will only add to the low double of xmm2.
    # Since ymm2[0] holds the sum, and xmm2 is the lower half, this is correct.
    
    # Multiply by alpha
    mulsd   %xmm0, %xmm2, %xmm2
    
    # Add to w[i]
    movsd   (%rbx, %rax, 8), %xmm3
    addsd   %xmm2, %xmm3, %xmm3
    movsd   %xmm3, (%rbx, %rax, 8)

    addq    $1, %rax
    jmp     .Lp4_i

.Lp4_done:

    # Epilogue
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

	.section .note.GNU-stack,"",@progbits
