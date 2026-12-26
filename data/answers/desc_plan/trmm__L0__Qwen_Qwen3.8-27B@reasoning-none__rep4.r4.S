    .text
    .globl trmm
    .p2align 4

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m
# rsi = n
# xmm0 = alpha
# rdx = A
# rcx = B

trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9

    # Save alpha
    movsd   %xmm0, %xmm1

    # Load arguments into callee-saved registers
    movq    %rdi, %r14       # r14 = m
    movq    %rsi, %r15       # r15 = n
    movq    %rdx, %r8        # r8 = A base
    movq    %rcx, %r9        # r9 = B base

    # Precompute strides in bytes
    leaq    0(,%r14,8), %r10 # r10 = m * 8
    leaq    0(,%r15,8), %r11 # r11 = n * 8

    # Broadcast alpha to ymm1
    vzeroall
    vbroadcastsd %xmm1, %ymm1

    xorl    %r12d, %r12d     # i = 0

.Louter_loop:
    cmpq    %r14, %r12       # if i >= m, exit
    jge     .Lend

    # Compute rbp = &B[i][0] = B + i * n * 8
    imulq   %r11, %r12, %rax # rax = i * (n*8)
    addq    %r9, %rax        # rax = B + i*n*8
    movq    %rax, %rbp       # rbp = &B[i][0]

    # Compute r13 = &A[i+1][i] = A + (i+1)*m*8 + i*8
    imulq   %r10, %r12, %rax # rax = i * m * 8
    addq    %r10, %rax       # rax = (i+1) * m * 8
    leaq    0(,%r12,8), %rcx # rcx = i * 8
    addq    %rcx, %rax       # rax = (i+1)*m*8 + i*8
    addq    %r8, %rax        # rax = A + (i+1)*m*8 + i*8
    movq    %rax, %r13       # r13 = &A[i+1][i]

    xorl    %rdx, %rdx       # j = 0

.Linner_loop:
    cmpq    %r15, %rdx       # if j >= n, next i
    jge     .Lnext_i

    # Check if we have at least 8 elements remaining
    movq    %r15, %rax
    subq    %rdx, %rax       # rax = n - j
    cmpq    $8, %rax
    jl      .Lscalar_tail

    # Vector path: process 8 columns j..j+7
    # Compute target pointer &B[i][j]
    leaq    0(,%rdx,8), %rax # rax = j * 8
    addq    %rbp, %rax       # rax = &B[i][j]
    movq    %rax, %rbx       # rbx = target pointer

    # Load initial accumulator: ymm2 = B[i][j..j+7]
    vmovapd 0(%rbx), %ymm2

    # Initialize k loop
    movq    %r12, %rcx       # rcx = k = i
    incq    %rcx             # k = i + 1
    movq    %r13, %r13       # r13 = ptr_A (already &A[i+1][i])

.Lk_loop:
    cmpq    %r14, %rcx       # if k >= m, end k-loop
    jge     .Lk_end

    # Load A[k][i]
    movsd   0(%r13), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Compute ptr_B_k = &B[k][j..j+7]
    # = B + k * (n*8) + j * 8
    imulq   %r11, %rcx, %rax # rax = k * (n*8)
    leaq    0(,%rdx,8), %r8  # r8 = j * 8
    addq    %r8, %rax        # rax = k*n*8 + j*8
    addq    %r9, %rax        # rax = &B[k][j]
    
    # Load B[k][j..j+7]
    vmovapd 0(%rax), %ymm3

    # FMA: ymm2 += ymm4 * ymm3
    # ymm4 = ymm4 * ymm3
    # ymm2 = ymm2 + ymm4
    vmulpd  %ymm3, %ymm4     # ymm4 = ymm3 * ymm4
    vaddpd  %ymm4, %ymm2     # ymm2 = ymm2 + ymm4

    # Update pointers
    addq    %r10, %r13       # r13 += m*8
    incq    %rcx             # k++
    jmp     .Lk_loop

.Lk_end:
    # Scale by alpha and store
    # ymm2 = ymm2 * ymm1
    # store ymm2 to 0(%rbx)
    vmulpd  %ymm1, %ymm2     # ymm2 = ymm2 * ymm1
    vmovapd %ymm2, 0(%rbx)   # Store to B[i][j..j+7]

    addq    $8, %rdx         # j += 8
    jmp     .Linner_loop

.Lscalar_tail:
    # Handle remaining n - j elements (1 to 7)
    # j is in rdx, n is in r15.
    # col = rdx + t, where t goes from 0 to n-rdx-1.
    movq    %r9, %rbx        # rbx = B base
    
    xorl    %r8d, %r8d       # r8 = t = 0

.Lscalar_j_loop:
    movq    %r15, %rax
    subq    %rdx, %rax       # rax = n - j
    cmpq    %rax, %r8
    jge     .Lscalar_j_end

    # col = rdx + r8
    leaq    (%rdx, %r8), %r9 # r9 = col

    # Load acc = B[i][col]
    # &B[i][col] = rbp + col*8
    leaq    0(,%r9,8), %rax  # rax = col * 8
    addq    %rbp, %rax       # rax = &B[i][col]
    movsd   0(%rax), %xmm2   # xmm2 = acc

    # Initialize k loop
    movq    %r12, %rcx       # rcx = k = i
    incq    %rcx             # k = i + 1
    movq    %r13, %r12       # r12 = ptr_A (reset to base for this i)

.Lscalar_k_loop:
    cmpq    %r14, %rcx       # if k >= m, end
    jge     .Lscalar_k_end

    # Load A[k][i]
    movsd   0(%r12), %xmm4

    # Compute ptr_B_k = &B[k][col]
    # = rbx + k*r11 + col*8
    imulq   %r11, %rcx, %rax # rax = k * n*8
    leaq    0(,%r9,8), %rcx  # rcx = col*8 (reusing rcx as temp, k value preserved in rax calculation? No, rax is k*n*8)
                             # Wait, rcx is k. We need k for loop control.
                             # Let's use r10 as temp? No, r10 is stride.
                             # Let's use r13 as temp? r13 is base_A.
                             # We need to be careful.
                             # imulq src, dst, out.
                             # imulq %r11, %rcx, %rax uses rcx as operand, result in rax. rcx is not modified.
                             # So we can use rax for intermediate.
                             
                             # rax = k * n*8
                             # We need to add col*8.
                             # leaq 0(,%r9,8), %r13 # r13 = col*8 (temp)
                             # addq %r13, %rax      # rax = k*n*8 + col*8
                             # addq %rbx, %rax      # rax = ptr_B_k
                             
                             # Let's do that to preserve rcx (k).
                             leaq 0(,%r9,8), %r13  # r13 = col*8
                             addq %r13, %rax        # rax = k*n*8 + col*8
                             addq %rbx, %rax        # rax = &B[k][col]
    
    movsd   0(%rax), %xmm5   # xmm5 = B[k][col]
    
    mulsd   %xmm5, %xmm4     # xmm4 = A[k][i] * B[k][col]
    addsd   %xmm4, %xmm2     # xmm2 += xmm4
    
    # Update ptr_A
    addq    %r10, %r12       # r12 += m*8
    incq    %rcx             # k++
    jmp     .Lscalar_k_loop

.Lscalar_k_end:
    # Scale by alpha and store
    movsd   %xmm1, %xmm3     # xmm3 = alpha
    mulsd   %xmm3, %xmm2     # xmm2 *= alpha
    movsd   %xmm2, 0(%rbp, %r9, 8) # Store to B[i][col]

    incq    %r8
    jmp     .Lscalar_j_loop

.Lscalar_j_end:
    jmp     .Lnext_i

.Lnext_i:
    incq    %r12
    jmp     .Louter_loop

.Lend:
    vzeroupper
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
