.section .text
.global bicg
.type bicg, @function

bicg:
    # ------------------------------------------------------------
    # Prologue: load 7th argument (r) and save callee-saved regs
    # ------------------------------------------------------------
    movq    8(%rsp), %r10          # r = 7th argument (on stack)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Move arguments into callee-saved registers
    # ------------------------------------------------------------
    movq    %rdi, %r12             # R12 = m
    movq    %rsi, %r13             # R13 = n
    movq    %rdx, %r14             # R14 = A
    movq    %rcx, %r15             # R15 = s
    movq    %r8,  %rbx             # RBX = q
    movq    %r9,  %rbp             # RBP = p

    # ------------------------------------------------------------
    # Precompute constants
    # ------------------------------------------------------------
    movq    %r12, %r11             # R11 = m
    shlq    $3, %r11               # R11 = m8 = m * 8 (bytes per row)
    movq    %r12, %r8              # R8 = m
    andq    $-4, %r8               # R8 = m_vec = m & ~3 (largest multiple of 4 ≤ m)

    # ------------------------------------------------------------
    # Initialize s[0..m-1] = 0.0
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0    # YMM0 = 0.0 (4 doubles)
    xorq    %rcx, %rcx             # j = 0

init_s_vec:
    cmpq    %r8, %rcx
    jge     init_s_scalar
    vmovupd %ymm0, (%r15,%rcx,8)   # store 4 zeros to s[j]
    addq    $4, %rcx
    jmp     init_s_vec

init_s_scalar:
    cmpq    %r12, %rcx
    jge     init_s_done
    vmovsd  %xmm0, (%r15,%rcx,8)   # store scalar zero
    incq    %rcx
    jmp     init_s_scalar

init_s_done:

    # ------------------------------------------------------------
    # Outer loop over i = 0 .. n-1
    # ------------------------------------------------------------
    xorq    %rdi, %rdi             # i = 0
    movq    %r14, %rax             # RAX = A_row = A (start of current row)

outer_loop:
    cmpq    %r13, %rdi
    jge     outer_done

    # Load r[i] and broadcast to YMM0
    vmovsd  (%r10,%rdi,8), %xmm0   # XMM0 = r[i]
    vbroadcastsd %xmm0, %ymm0      # YMM0 = [r[i], r[i], r[i], r[i]]

    # Clear vector accumulator for q[i]
    vxorpd  %ymm1, %ymm1, %ymm1    # YMM1 = 0.0
    # Clear scalar accumulator for q[i] remainder
    vxorpd  %xmm6, %xmm6, %xmm6    # XMM6 = 0.0

    # Inner vector loop over j = 0 .. m_vec-1 step 4
    xorq    %rcx, %rcx             # j = 0

inner_vec_loop:
    cmpq    %r8, %rcx
    jge     inner_vec_done

    # Load A[i*m + j .. j+3]
    vmovupd (%rax,%rcx,8), %ymm2   # YMM2 = A[i][j..j+3]
    # Load p[j .. j+3]
    vmovupd (%rbp,%rcx,8), %ymm3   # YMM3 = p[j..j+3]
    # Load s[j .. j+3]
    vmovupd (%r15,%rcx,8), %ymm4   # YMM4 = s[j..j+3]

    # q[i] += A * p   (vector part)
    vmulpd  %ymm3, %ymm2, %ymm5    # YMM5 = A * p
    vaddpd  %ymm5, %ymm1, %ymm1    # YMM1 += YMM5

    # s[j] += r[i] * A
    vmulpd  %ymm2, %ymm0, %ymm5    # YMM5 = r[i] * A
    vaddpd  %ymm5, %ymm4, %ymm4    # YMM4 += YMM5
    vmovupd %ymm4, (%r15,%rcx,8)   # store updated s

    addq    $4, %rcx
    jmp     inner_vec_loop

inner_vec_done:
    # Reduce YMM1 (4 doubles) to scalar and add to XMM6
    vextractf128 $1, %ymm1, %xmm7  # XMM7 = high 128 bits of YMM1
    vaddpd  %xmm7, %xmm1, %xmm1    # XMM1 = low + high
    vhaddpd %xmm1, %xmm1, %xmm1    # XMM1 = horizontal add
    vaddsd  %xmm1, %xmm6, %xmm6    # XMM6 += reduced sum

    # Inner scalar remainder loop j = m_vec .. m-1
inner_scalar_loop:
    cmpq    %r12, %rcx
    jge     inner_scalar_done

    # Load scalar A[i*m + j]
    vmovsd  (%rax,%rcx,8), %xmm2   # XMM2 = A[i][j]
    # Load scalar p[j]
    vmovsd  (%rbp,%rcx,8), %xmm3   # XMM3 = p[j]
    # Load scalar s[j]
    vmovsd  (%r15,%rcx,8), %xmm4   # XMM4 = s[j]

    # q[i] += A * p
    vmulsd  %xmm3, %xmm2, %xmm5    # XMM5 = A * p
    vaddsd  %xmm5, %xmm6, %xmm6    # XMM6 += XMM5

    # s[j] += r[i] * A
    vmulsd  %xmm0, %xmm2, %xmm5    # XMM5 = r[i] * A
    vaddsd  %xmm5, %xmm4, %xmm4    # XMM4 += XMM5
    vmovsd  %xmm4, (%r15,%rcx,8)   # store updated s

    incq    %rcx
    jmp     inner_scalar_loop

inner_scalar_done:
    # Store q[i]
    vmovsd  %xmm6, (%rbx,%rdi,8)   # q[i] = XMM6

    # Advance to next row
    incq    %rdi
    addq    %r11, %rax             # A_row += m8
    jmp     outer_loop

outer_done:

    # ------------------------------------------------------------
    # Epilogue: restore callee-saved registers and return
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
