.section .text
.globl lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments: n in %rdi, A in %rsi, ipiv in %rdx
    movq %rdi, %r12          # n
    movq %rsi, %r13          # A base
    movq %rdx, %r14          # ipiv base
    movq $-1, %r15           # first_zero = -1

    # Compute stride = n * 8
    movq %r12, %r11
    shlq $3, %r11            # %r11 = stride

    # Prepare absolute value mask in %xmm7 (0x7fffffffffffffff in both lanes)
    movabsq $0x7fffffffffffffff, %rax
    vmovq %rax, %xmm7
    vmovddup %xmm7, %xmm7    # duplicate low 64 bits to high 64 bits

    xorq %rbx, %rbx          # k = 0

outer_loop:
    cmpq %r12, %rbx
    jge outer_done

    # Compute k8 = k * 8
    movq %rbx, %r10
    shlq $3, %r10            # %r10 = k8

    # Pivot search in column k
    vxorpd %xmm0, %xmm0, %xmm0   # max_abs = 0.0
    movq %rbx, %rsi              # p = k
    movq %rbx, %rdi              # i = k

pivot_loop:
    cmpq %r12, %rdi
    jge pivot_done

    # Compute address of A[i][k] = A + i*stride + k8
    movq %rdi, %rax
    imulq %r11, %rax             # i * stride
    addq %r13, %rax              # + A base
    addq %r10, %rax              # + k8
    vxorpd %xmm1, %xmm1, %xmm1   # clear high bits
    vmovsd (%rax), %xmm1         # load A[i][k]
    vandpd %xmm7, %xmm1, %xmm1   # absolute value

    # Compare with max_abs
    vucomisd %xmm0, %xmm1        # compare current (xmm1) with max (xmm0)
    jbe not_greater              # if current <= max, skip
    vmovapd %xmm1, %xmm0         # max_abs = current
    movq %rdi, %rsi              # p = i
not_greater:
    incq %rdi
    jmp pivot_loop

pivot_done:
    # Store pivot index in ipiv[k]
    movq %rsi, (%r14, %rbx, 8)

    # Check if max_abs is zero
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je zero_pivot

    # Non-zero pivot: compute row_k_base = A + k*stride
    movq %rbx, %rax
    imulq %r11, %rax
    addq %r13, %rax
    movq %rax, %rdi              # %rdi = row_k_base

    # Swap rows if p != k
    cmpq %rsi, %rbx
    je no_swap

    # Compute row_p_base = A + p*stride
    movq %rsi, %rax
    imulq %r11, %rax
    addq %r13, %rax
    movq %rax, %rsi              # %rsi = row_p_base

    # Swap rows using vectorized (4 doubles) and scalar remainder
    movq %r12, %rcx
    shrq $2, %rcx                # vec_count = n / 4
    xorq %r8, %r8                # element index (bytes)
    testq %rcx, %rcx
    jz swap_remainder
swap_vec_loop:
    vmovupd (%rdi, %r8), %ymm0
    vmovupd (%rsi, %r8), %ymm1
    vmovupd %ymm1, (%rdi, %r8)
    vmovupd %ymm0, (%rsi, %r8)
    addq $32, %r8                # 4 doubles * 8 bytes = 32
    decq %rcx
    jnz swap_vec_loop
swap_remainder:
    movq %r12, %rcx
    andq $3, %rcx                # rem = n % 4
    testq %rcx, %rcx
    jz no_swap
swap_scalar_loop:
    vmovsd (%rdi, %r8), %xmm0
    vmovsd (%rsi, %r8), %xmm1
    vmovsd %xmm1, (%rdi, %r8)
    vmovsd %xmm0, (%rsi, %r8)
    addq $8, %r8
    decq %rcx
    jnz swap_scalar_loop

no_swap:
    # Load pivot value A[k][k] = row_k_base + k8
    vmovsd (%rdi, %r10), %xmm0

    # Compute row_k_update_ptr = row_k_base + k8 + 8 (column k+1)
    leaq 8(%rdi, %r10), %rsi

    # Elimination for rows i = k+1 .. n-1
    leaq 1(%rbx), %rbp           # i = k+1
    cmpq %r12, %rbp
    jge next_k

elim_i_loop:
    # row_i_base = A + i * stride
    movq %rbp, %rax
    imulq %r11, %rax
    addq %r13, %rax
    movq %rax, %rdi              # %rdi = row_i_base

    # factor = A[i][k] / pivot
    vmovsd (%rdi, %r10), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi, %r10)   # store L factor

    # row_i_update_ptr = row_i_base + k8 + 8
    leaq 8(%rdi, %r10), %r9

    # length = n - k - 1
    movq %r12, %rdx
    subq %rbx, %rdx
    decq %rdx

    # Broadcast factor to YMM
    vbroadcastsd %xmm1, %ymm1

    # Vectorized update
    movq %rdx, %rcx
    shrq $2, %rcx                # vec_count
    xorq %r8, %r8                # offset in bytes
    testq %rcx, %rcx
    jz elim_scalar
elim_vec_loop:
    vmovupd (%rsi, %r8), %ymm0
    vmovupd (%r9, %r8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm3
    vsubpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %r8)
    addq $32, %r8
    decq %rcx
    jnz elim_vec_loop

elim_scalar:
    movq %rdx, %rcx
    andq $3, %rcx                # rem
    testq %rcx, %rcx
    jz elim_done
elim_scalar_loop:
    vmovsd (%rsi, %r8), %xmm2
    vmovsd (%r9, %r8), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vsubsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r9, %r8)
    addq $8, %r8
    decq %rcx
    jnz elim_scalar_loop

elim_done:
    incq %rbp
    cmpq %r12, %rbp
    jl elim_i_loop

next_k:
    incq %rbx
    jmp outer_loop

zero_pivot:
    cmpq $-1, %r15
    jne zero_continue
    movq %rbx, %r15
zero_continue:
    incq %rbx
    jmp outer_loop

outer_done:
    movq %r15, %rax
    cmpq $-1, %rax
    je return_zero
    incq %rax
    jmp return_done
return_zero:
    xorq %rax, %rax
return_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lu, .-lu

.section .note.GNU-stack,"",@progbits
