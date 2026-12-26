.section .text
.globl heat3d
.align 16
heat3d:
    # Prologue: save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load arguments
    mov %rdi, %r15        # tsteps
    mov %rsi, %r13        # n
    mov %rdx, %r8         # A (src)
    mov %rcx, %r9         # B (dst)

    # Compute stride_i = n * n * 8
    mov %r13, %rax
    imul %r13, %rax       # n*n
    shl $3, %rax          # *8
    mov %rax, %r10        # stride_i

    # Compute stride_j = n * 8
    mov %r13, %rax
    shl $3, %rax
    mov %rax, %r11        # stride_j

    # Compute n_minus_2 = n - 2
    mov %r13, %rax
    sub $2, %rax
    mov %rax, %r13        # n_minus_2

    # Compute k_limit_vec = (n - 5) * 8 (0 if n < 5)
    mov %r13, %rax
    add $2, %rax          # n again
    sub $5, %rax          # n-5
    test %rax, %rax
    jle .Lk_limit_zero
    shl $3, %rax
    mov %rax, %r14        # k_limit_vec
    jmp .Lk_limit_done
.Lk_limit_zero:
    xor %r14, %r14        # 0
.Lk_limit_done:

    # Load constants: 0.125 and 0.25
    vmovapd .Lc0_125(%rip), %ymm2
    vmovapd .Lc_quarter(%rip), %ymm3

    # Half-step counter (2 per tstep)
    mov $2, %r12

    # Outer loop over tsteps
    test %r15, %r15
    jle .Lend_tsteps
.Ltstep_loop:
.Lhalf_step_loop:
    # Save src/dst pointers so we can use %r8/%r9 as scratch
    push %r8
    push %r9

    # base_i_src = src + stride_i (i=1)
    mov %r8, %rsi
    add %r10, %rsi
    # base_i_dst = dst + stride_i
    mov %r9, %rdi
    add %r10, %rdi

    # Loop over i = 1 .. n-2
    mov $1, %rbx
.Li_loop:
    cmp %r13, %rbx
    jg .Li_loop_end

    # base_ij_src = base_i_src + stride_j (j=1)
    mov %rsi, %rcx
    add %r11, %rcx
    # base_ij_dst = base_i_dst + stride_j
    mov %rdi, %rdx
    add %r11, %rdx

    # Save base_i_src and base_i_dst (in rsi, rdi) on stack
    push %rsi
    push %rdi

    # Loop over j = 1 .. n-2
    mov $1, %rbp
.Lj_loop:
    cmp %r13, %rbp
    jg .Lj_loop_end

    # Vectorized loop over k (step 4)
    mov $8, %rax          # k=1 => byte offset 8
    cmp %r14, %rax
    jg .Lvec_loop_end
.Lvec_loop:
    # Load center
    vmovupd (%rcx,%rax), %ymm0

    # Load six neighbors using %r8 as scratch register
    # i-1
    mov %rcx, %r8
    sub %r10, %r8
    vmovupd (%r8,%rax), %ymm4
    # i+1
    mov %rcx, %r8
    add %r10, %r8
    vmovupd (%r8,%rax), %ymm5
    # j-1
    mov %rcx, %r8
    sub %r11, %r8
    vmovupd (%r8,%rax), %ymm6
    # j+1
    mov %rcx, %r8
    add %r11, %r8
    vmovupd (%r8,%rax), %ymm7
    # k-1
    vmovupd -8(%rcx,%rax), %ymm8
    # k+1
    vmovupd 8(%rcx,%rax), %ymm9

    # Sum the six neighbors
    vaddpd %ymm4, %ymm5, %ymm1
    vaddpd %ymm6, %ymm1, %ymm1
    vaddpd %ymm7, %ymm1, %ymm1
    vaddpd %ymm8, %ymm1, %ymm1
    vaddpd %ymm9, %ymm1, %ymm1

    # Compute new value: 0.25*center + 0.125*sum_neighbors
    vmulpd %ymm3, %ymm0, %ymm0        # 0.25 * center
    vmulpd %ymm2, %ymm1, %ymm1        # 0.125 * sum
    vaddpd %ymm1, %ymm0, %ymm0

    # Store result
    vmovupd %ymm0, (%rdx,%rax)

    add $32, %rax
    cmp %r14, %rax
    jle .Lvec_loop
.Lvec_loop_end:

    # Scalar loop for remaining k (at most 3 iterations)
    shr $3, %rax              # k index
.Lscalar_loop:
    cmp %r13, %rax
    jg .Lscalar_loop_end

    # Load center
    vmovsd (%rcx,%rax,8), %xmm0

    # Load six neighbors
    # i-1
    mov %rcx, %r8
    sub %r10, %r8
    vmovsd (%r8,%rax,8), %xmm4
    # i+1
    mov %rcx, %r8
    add %r10, %r8
    vmovsd (%r8,%rax,8), %xmm5
    # j-1
    mov %rcx, %r8
    sub %r11, %r8
    vmovsd (%r8,%rax,8), %xmm6
    # j+1
    mov %rcx, %r8
    add %r11, %r8
    vmovsd (%r8,%rax,8), %xmm7
    # k-1
    vmovsd -8(%rcx,%rax,8), %xmm8
    # k+1
    vmovsd 8(%rcx,%rax,8), %xmm9

    # Sum neighbors
    vaddsd %xmm4, %xmm5, %xmm1
    vaddsd %xmm6, %xmm1, %xmm1
    vaddsd %xmm7, %xmm1, %xmm1
    vaddsd %xmm8, %xmm1, %xmm1
    vaddsd %xmm9, %xmm1, %xmm1

    # Compute new value
    vmulsd %xmm3, %xmm0, %xmm0
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Store result
    vmovsd %xmm0, (%rdx,%rax,8)

    inc %rax
    jmp .Lscalar_loop
.Lscalar_loop_end:

    # Increment j: move to next j-plane
    add %r11, %rcx
    add %r11, %rdx
    inc %rbp
    jmp .Lj_loop
.Lj_loop_end:

    # Restore base_i_src and base_i_dst
    pop %rdi
    pop %rsi

    # Increment i: move to next i-plane
    add %r10, %rsi
    add %r10, %rdi
    inc %rbx
    jmp .Li_loop
.Li_loop_end:

    # Restore src/dst pointers
    pop %r9
    pop %r8

    # Swap src and dst for next half-step
    mov %r8, %rax
    mov %r9, %r8
    mov %rax, %r9

    dec %r12
    jnz .Lhalf_step_loop

    # Reset half-step counter
    mov $2, %r12
    dec %r15
    jnz .Ltstep_loop
.Lend_tsteps:

    # Epilogue
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 32
.Lc0_125:
    .double 0.125, 0.125, 0.125, 0.125
.Lc_quarter:
    .double 0.25, 0.25, 0.25, 0.25
