.section .text
.globl heat3d
.align 16
heat3d:
    # Prologue: save callee-saved registers and set up frame pointer
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Allocate space for n_minus_2 and k_limit_vec (16 bytes)
    sub $16, %rsp

    # Load arguments
    mov %rdi, %r15        # tsteps
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A
    mov %rcx, %r12        # B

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
    mov %rax, -56(%rbp)   # store n_minus_2

    # Compute k_limit_vec = (n - 5) * 8 (0 if n < 5)
    mov %r13, %rax
    sub $5, %rax
    test %rax, %rax
    jle .Lk_limit_zero
    shl $3, %rax
    mov %rax, -48(%rbp)   # store k_limit_vec
    jmp .Lk_limit_done
.Lk_limit_zero:
    mov $0, -48(%rbp)
.Lk_limit_done:

    # Load constants (0.125 and 0.25) into YMM registers
    vmovapd .Lc0_125(%rip), %ymm2
    vmovapd .Lc0_25(%rip), %ymm3

    # Initialize src and dst for the first half-step
    mov %r14, %rdx        # src = A
    mov %r12, %rcx        # dst = B

    # Load loop-invariant values into registers
    mov -56(%rbp), %r13   # n_minus_2
    mov -48(%rbp), %r14   # k_limit_vec
    # r15 = tsteps, r12 free for half-step counter

    # Outer loop over tsteps
    test %r15, %r15
    jle .Lend_tsteps
.Ltstep_loop:
    # Two half-steps per tstep
    mov $2, %r12          # half-step counter
.Lhalf_step_loop:
        # Save src and dst for swapping at the end
        push %rdx
        push %rcx

        # base_i_src = src + stride_i (i=1)
        mov %rdx, %r8
        add %r10, %r8
        # base_i_dst = dst + stride_i
        mov %rcx, %r9
        add %r10, %r9

        # Loop over i = 1 .. n-2
        mov $1, %rbx
.Li_loop:
        cmp %r13, %rbx
        jg .Li_loop_end

        # base_ij_src = base_i_src + stride_j (j=1)
        mov %r8, %rsi
        add %r11, %rsi
        # base_ij_dst = base_i_dst + stride_j
        mov %r9, %rdi
        add %r11, %rdi

        # Loop over j = 1 .. n-2
        mov $1, %rbp
.Lj_loop:
        cmp %r13, %rbp
        jg .Lj_loop_end

        # Save base_i_src and base_i_dst
        push %r8
        push %r9

        # Compute neighbor plane pointers for current (i,j)
        mov %rsi, %rax
        sub %r10, %rax            # i-1 plane
        mov %rsi, %rdx
        add %r10, %rdx            # i+1 plane
        mov %rsi, %rcx
        sub %r11, %rcx            # j-1 plane
        mov %rsi, %r8
        add %r11, %r8             # j+1 plane (reuse r8)

        # Save j counter, use rbp for k_offset (byte offset)
        push %rbp
        mov $8, %rbp              # k=1 => byte offset 8

        # Vectorized loop over k (step 4)
        cmp %r14, %rbp
        jg .Lvec_loop_end
.Lvec_loop:
        # Load center and six neighbors
        vmovupd (%rsi,%rbp), %ymm0        # center
        vmovupd (%rax,%rbp), %ymm4        # i-1
        vmovupd (%rdx,%rbp), %ymm5        # i+1
        vmovupd (%rcx,%rbp), %ymm6        # j-1
        vmovupd (%r8,%rbp), %ymm7         # j+1
        vmovupd -8(%rsi,%rbp), %ymm8      # k-1
        vmovupd 8(%rsi,%rbp), %ymm9       # k+1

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
        vmovupd %ymm0, (%rdi,%rbp)

        add $32, %rbp
        cmp %r14, %rbp
        jle .Lvec_loop
.Lvec_loop_end:

        # Scalar loop for remaining k (at most 3 iterations)
        mov %rbp, %rax
        shr $3, %rax              # k index
.Lscalar_loop:
        cmp %r13, %rax
        jg .Lscalar_loop_end

        lea (%rsi,%rbp), %rdx     # center address
        vmovsd (%rdx), %xmm0      # center

        # Load neighbors (using rcx as temporary)
        mov %rdx, %rcx
        sub %r10, %rcx
        vmovsd (%rcx), %xmm4      # i-1
        mov %rdx, %rcx
        add %r10, %rcx
        vmovsd (%rcx), %xmm5      # i+1
        mov %rdx, %rcx
        sub %r11, %rcx
        vmovsd (%rcx), %xmm6      # j-1
        mov %rdx, %rcx
        add %r11, %rcx
        vmovsd (%rcx), %xmm7      # j+1
        vmovsd -8(%rdx), %xmm8    # k-1
        vmovsd 8(%rdx), %xmm9     # k+1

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
        lea (%rdi,%rbp), %rcx
        vmovsd %xmm0, (%rcx)

        add $8, %rbp
        inc %rax
        jmp .Lscalar_loop
.Lscalar_loop_end:

        # Restore j counter and base_i pointers
        pop %rbp
        pop %r9
        pop %r8

        inc %rbp
        jmp .Lj_loop
.Lj_loop_end:

        # Increment i: move to next i-plane
        add %r10, %r8
        add %r10, %r9
        inc %rbx
        jmp .Li_loop
.Li_loop_end:

        # Swap src and dst for next half-step
        pop %rcx
        pop %rdx

        dec %r12
        jnz .Lhalf_step_loop

    dec %r15
    jnz .Ltstep_loop
.Lend_tsteps:

    # Epilogue
    vzeroupper
    add $16, %rsp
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
.Lc0_25:
    .double 0.25, 0.25, 0.25, 0.25
