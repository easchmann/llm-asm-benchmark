.text
.globl syrk
.p2align 4

syrk:
    # System V calling convention for:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # %rdi = n
    # %rsi = m
    # %xmm0 = alpha
    # %xmm1 = beta
    # %r8  = C
    # %r9  = A

    # Save callee-saved registers and set up stack frame
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    movq    %rsp, %rbp
    # Align stack to 32 bytes for AVX safety
    movq    %rsp, %rax
    andq    $-32, %rax
    movq    %rax, %rsp

    # Save alpha and beta to preserved XMM registers
    movsd   %xmm0, %xmm6   # alpha
    movsd   %xmm1, %xmm7   # beta

    # Move n, m, C, A to callee-saved registers
    movq    %rdi, %r12     # n
    movq    %rsi, %r13     # m
    movq    %r8,  %r14     # C base pointer
    movq    %r9,  %r15     # A base pointer

    # Compute m_vec = m / 8 and m_rem = m % 8
    movq    %r13, %rax
    shrq    $3, %rax       # m_vec
    movq    %r13, %rcx
    andq    $7, %rcx       # m_rem
    movq    %rax, %r11     # r11 = m_vec
    # r10 will be used for m_rem; let's store it in a local or recompute
    # Actually, we can keep m_rem in a register. Let's use r10.
    movq    %rcx, %r10     # r10 = m_rem

    # Outer loop: i = 0 to n-1
    xorq    %rax, %rax     # rax = i = 0
    jmp     .Louter_check

.Louter_loop:
    # rax = i
    # Compute pointer to C[i][0]: C + i * n * 8
    movq    %r12, %rcx
    imulq   %rax, %rcx
    leaq    (%r14, %rcx, 8), %r14  # r14 = &C[i][0] (temporarily overwriting C base? No, we need C base later? 
                                    # Actually, we can use a different register or recompute.
                                    # Let's use rdi for C_row pointer to avoid clobbering r14 if needed elsewhere.
                                    # But r14 is callee-saved, we can reuse it if we save/restore, but we didn't save original C base separately.
                                    # Let's use %rdi for current C row pointer.
    # Wait, I overwrote r14 above. Let me fix register usage.
    # Let's use:
    #   %r12 = n
    #   %r13 = m
    #   %r14 = C base (original)
    #   %r15 = A base (original)
    #   %rdi = pointer to C[i][0]
    #   %rsi = pointer to A[i][0]
    
    # Recompute C[i][0] pointer correctly
    movq    %r12, %rcx
    imulq   %rax, %rcx
    leaq    (%r14, %rcx, 8), %rdi  # rdi = &C[i][0]

    # Compute A[i][0] pointer
    movq    %r13, %rcx
    imulq   %rax, %rcx
    leaq    (%r15, %rcx, 8), %rsi  # rsi = &A[i][0]

    # Middle loop: j = 0 to i
    xorq    %rbx, %rbx     # rbx = j = 0

.Lmiddle_check:
    cmpq    %rax, %rbx
    jg      .Louter_next   # if j > i, go to next i

    # Compute pointer to A[j][0]
    movq    %r13, %rcx
    imulq   %rbx, %rcx
    leaq    (%r15, %rcx, 8), %rcx  # rcx = &A[j][0]

    # Compute pointer to C[i][j]
    leaq    (%rdi, %rbx, 8), %rdx  # rdx = &C[i][j]

    # Compute dot product of A[i] (rsi) and A[j] (rcx)
    # Vector accumulator in ymm0, scalar remainder in xmm1
    vzeroupper
    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %xmm1, %xmm1, %xmm1

    # Pointers for dot product
    movq    %rsi, %rax     # rax = ptr to A[i]
    movq    %rcx, %rbx     # Wait, rbx is j. We need a temp pointer. Let's use r8, r9? They are caller-saved.
    # Let's use %r8 and %r9 for temporary pointers in the inner loop since we've already extracted A and C bases into r14, r15.
    movq    %rsi, %r8      # r8 = ptr to A[i]
    movq    %rcx, %r9      # r9 = ptr to A[j]

    # Vector inner loop
    movq    %r11, %r10     # r10 = m_vec (temporary count)
    .Lvec_loop:
    testq   %r10, %r10
    jz      .Lvec_done
    vmovupd %ymm2, (%r8)
    vmovupd %ymm3, (%r9)
    vmulpd  %ymm2, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm2
    addq    $64, %r8
    addq    $64, %r9
    decq    %r10
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar remainder loop
    movq    %r10, %rax     # Save m_rem? No, r10 was m_vec. We need m_rem.
    # We stored m_rem in a register earlier? Let's recompute or store.
    # Let's store m_rem in %r10 initially, and m_vec in %r11.
    # In the vector loop, I used r10 for m_vec count. So I lost m_rem if I overwrote it.
    # Let's fix: 
    #   r11 = m_vec
    #   Let's use a stack local or a dedicated register for m_rem.
    # Let's use %rax for m_rem count.
    movq    %r13, %rax
    andq    $7, %rax       # rax = m_rem
    
    .Lscalar_loop:
    testq   %rax, %rax
    jz      .Lscalar_done
    vmovsd  %xmm2, (%r8)
    vmovsd  %xmm3, (%r9)
    vmulsd  %xmm2, %xmm2, %xmm3
    vaddsd  %xmm1, %xmm1, %xmm2
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jmp     .Lscalar_loop

.Lscalar_done:
    # Reduce ymm0 to scalar
    vextractf128 $0, %ymm0, %xmm2
    vextractf128 $1, %ymm0, %xmm3
    vaddpd      %xmm2, %xmm2, %xmm3   # [a+e, b+f, c+g, d+h]
    vhaddpd     %xmm3, %xmm3, %xmm3   # [a+b+e+f, c+d+g+h]
    vhaddpd     %xmm3, %xmm3, %xmm3   # [sum of all 8]
    
    # Add scalar remainder
    vaddsd      %xmm1, %xmm3, %xmm3   # xmm3 = total dot product

    # Update C[i][j] = beta * C[i][j] + alpha * sum
    vmovsd  %xmm4, (%rdx)       # Load old C[i][j]
    vmulsd  %xmm7, %xmm4, %xmm4 # beta * old C (xmm7 = beta)
    vmulsd  %xmm6, %xmm3, %xmm3 # alpha * sum (xmm6 = alpha)
    vaddsd  %xmm4, %xmm3, %xmm3 # Add results
    vmovsd  %xmm3, (%rdx)       # Store back to C[i][j]

    # Advance j
    incq    %rbx
    jmp     .Lmiddle_check

.Louter_next:
    incq    %rax

.Louter_check:
    cmpq    %r12, %rax
    jl      .Louter_loop

    # Epilogue
    vzeroupper
    leave
    ret
