.text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movq    %r8,  %r14          # C (base)
    movq    %r9,  %r15          # A (base)
    vmovapd %xmm0, %xmm4        # alpha (low 64 bits)
    vmovapd %xmm1, %xmm5        # beta  (low 64 bits)

    # Precompute row strides in bytes
    leaq    (,%r12,8), %r8      # stride_C_row = n * 8
    leaq    (,%r13,8), %r9      # stride_A_row = m * 8

    # Vector loop limit: largest multiple of 4 <= m
    movq    %r13, %rdx
    andq    $-4, %rdx           # m_vec_limit

    # Initialize outer-loop pointers
    movq    %r14, %r10          # C_i_ptr = C
    movq    %r15, %r11          # row_i_ptr = A
    xorq    %rbx, %rbx          # i = 0

.outer_loop:
    cmpq    %r12, %rbx
    jge     .outer_done

    movq    %r15, %rax          # row_j_ptr = A
    xorq    %rbp, %rbp          # j = 0

.inner_loop:
    cmpq    %rbx, %rbp
    jg      .inner_done

    # Dot product of row_i_ptr (r11) and row_j_ptr (rax)
    vxorpd  %ymm6, %ymm6, %ymm6     # clear accumulator
    xorq    %rcx, %rcx              # k = 0

.vec_loop:
    cmpq    %rdx, %rcx
    jge     .vec_done

    vmovupd (%r11,%rcx,8), %ymm0    # load A[i, k:k+4)
    vmovupd (%rax,%rcx,8), %ymm1    # load A[j, k:k+4)
    vmulpd  %ymm1, %ymm0, %ymm0     # ymm0 = ymm0 * ymm1
    vaddpd  %ymm0, %ymm6, %ymm6     # accumulate
    addq    $4, %rcx
    jmp     .vec_loop

.vec_done:
    # Scalar remainder loop
.scalar_loop:
    cmpq    %r13, %rcx
    jge     .scalar_done

    vmovsd  (%r11,%rcx,8), %xmm0    # A[i, k]
    vmovsd  (%rax,%rcx,8), %xmm1    # A[j, k]
    vmulsd  %xmm1, %xmm0, %xmm0     # multiply
    vaddsd  %xmm0, %xmm6, %xmm6     # accumulate (low 64 bits of ymm6)
    incq    %rcx
    jmp     .scalar_loop

.scalar_done:
    # Horizontal sum of 4 doubles in ymm6 -> xmm6[0]
    # Use horizontal add (vhaddpd) to sum pairs within each 128-bit lane
    vhaddpd %ymm6, %ymm6, %ymm6     # ymm6[0]=p0+p1, ymm6[1]=p2+p3, ymm6[2,3]=0
    # Extract high 128 bits (zero) and add to low
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6     # xmm6 = [p0+p1, p2+p3]
    # Horizontal add again to sum the two remaining doubles
    vhaddpd %xmm6, %xmm6, %xmm6     # xmm6[0] = p0+p1+p2+p3

    # Scale dot product by alpha
    vmulsd  %xmm4, %xmm6, %xmm6

    # Load C[i, j], scale by beta, add alpha*dot, store
    vmovsd  (%r10,%rbp,8), %xmm7    # C[i, j]
    vmulsd  %xmm5, %xmm7, %xmm7     # *= beta
    vaddsd  %xmm6, %xmm7, %xmm7     # += alpha * dot
    vmovsd  %xmm7, (%r10,%rbp,8)    # store back

    # Next j
    incq    %rbp
    addq    %r9, %rax               # row_j_ptr += stride_A_row
    jmp     .inner_loop

.inner_done:
    # Next i
    incq    %rbx
    addq    %r9, %r11               # row_i_ptr += stride_A_row
    addq    %r8, %r10               # C_i_ptr += stride_C_row
    jmp     .outer_loop

.outer_done:
    # Clear upper YMM state to avoid AVX-SSE transition penalties
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
