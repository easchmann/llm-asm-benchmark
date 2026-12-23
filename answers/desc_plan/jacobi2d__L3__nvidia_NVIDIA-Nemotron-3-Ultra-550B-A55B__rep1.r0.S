.section .rodata
.align 8
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to callee-saved registers
    mov %rdi, %rbp        # tsteps
    mov %rsi, %rbx        # n
    mov %rdx, %r12        # A
    mov %rcx, %r13        # B

    # Compute stride = n * 8 (bytes)
    mov %rbx, %r14
    shl $3, %r14

    # Compute n_minus_2 = n - 2
    lea -2(%rbx), %r15

    # Broadcast 0.2 to all lanes of YMM0
    vpbroadcastsd const_0_2(%rip), %ymm0

    # Check if tsteps == 0
    test %rbp, %rbp
    jz .Lend

.Louter_loop:
    # ---------------------------------------------------------
    # Sweep 1: src = A (r12), dest = B (r13)
    # ---------------------------------------------------------
    mov %r12, %r8         # src_base
    mov %r13, %r9         # dest_base

    # Compute vector loop limit: vec_limit = n_minus_2 - 3
    mov %r15, %r10
    sub $3, %r10

    mov $1, %r11          # row index i = 1

.Lsweep1_row_loop:
    # ---- Compute row pointers for current i ----
    # src_row_center = src_base + i * stride
    mov %r11, %rax
    imul %r14, %rax
    add %r8, %rax
    mov %rax, %rcx        # %rcx = src_row_center

    # src_row_up = src_row_center - stride
    mov %rcx, %rdx
    sub %r14, %rdx        # %rdx = src_row_up

    # src_row_down = src_row_center + stride
    mov %rcx, %rsi
    add %r14, %rsi        # %rsi = src_row_down

    # dest_row = dest_base + i * stride
    mov %r11, %rax
    imul %r14, %rax
    add %r9, %rax
    mov %rax, %rdi        # %rdi = dest_row

    # ---- Column loop over j = 1 .. n_minus_2 ----
    mov $1, %rax          # j = 1

    # ----- Vectorized part (4 doubles per iteration) -----
.Lsweep1_vec_loop:
    cmp %r10, %rax
    jg .Lsweep1_scalar_loop

    # Load 5 vectors (unaligned, 32 bytes each)
    vmovupd (%rcx, %rax, 8), %ymm1      # center
    vmovupd (%rdx, %rax, 8), %ymm2      # up
    vmovupd (%rsi, %rax, 8), %ymm3      # down
    vmovupd -8(%rcx, %rax, 8), %ymm4    # left (j-1)
    vmovupd 8(%rcx, %rax, 8), %ymm5     # right (j+1)

    # Sum = center + up + down + left + right
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1

    # Multiply by 0.2
    vmulpd %ymm0, %ymm1, %ymm1

    # Store result
    vmovupd %ymm1, (%rdi, %rax, 8)

    add $4, %rax            # j += 4
    jmp .Lsweep1_vec_loop

    # ----- Scalar tail (1 double per iteration) -----
.Lsweep1_scalar_loop:
    cmp %r15, %rax
    jg .Lsweep1_row_done

    # Load 5 scalars
    movsd (%rcx, %rax, 8), %xmm1      # center
    movsd (%rdx, %rax, 8), %xmm2      # up
    movsd (%rsi, %rax, 8), %xmm3      # down
    movsd -8(%rcx, %rax, 8), %xmm4    # left
    movsd 8(%rcx, %rax, 8), %xmm5     # right

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1                # * 0.2
    movsd %xmm1, (%rdi, %rax, 8)      # store

    inc %rax
    jmp .Lsweep1_scalar_loop

.Lsweep1_row_done:
    inc %r11
    cmp %r15, %r11
    jle .Lsweep1_row_loop

    # ---------------------------------------------------------
    # Sweep 2: src = B (r13), dest = A (r12)
    # ---------------------------------------------------------
    mov %r13, %r8         # src_base
    mov %r12, %r9         # dest_base

    # Compute vector loop limit: vec_limit = n_minus_2 - 3
    mov %r15, %r10
    sub $3, %r10

    mov $1, %r11          # row index i = 1

.Lsweep2_row_loop:
    # ---- Compute row pointers for current i ----
    mov %r11, %rax
    imul %r14, %rax
    add %r8, %rax
    mov %rax, %rcx        # %rcx = src_row_center

    mov %rcx, %rdx
    sub %r14, %rdx        # %rdx = src_row_up

    mov %rcx, %rsi
    add %r14, %rsi        # %rsi = src_row_down

    mov %r11, %rax
    imul %r14, %rax
    add %r9, %rax
    mov %rax, %rdi        # %rdi = dest_row

    # ---- Column loop over j = 1 .. n_minus_2 ----
    mov $1, %rax          # j = 1

    # ----- Vectorized part -----
.Lsweep2_vec_loop:
    cmp %r10, %rax
    jg .Lsweep2_scalar_loop

    vmovupd (%rcx, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    vmovupd (%rsi, %rax, 8), %ymm3
    vmovupd -8(%rcx, %rax, 8), %ymm4
    vmovupd 8(%rcx, %rax, 8), %ymm5

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1

    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rdi, %rax, 8)

    add $4, %rax
    jmp .Lsweep2_vec_loop

    # ----- Scalar tail -----
.Lsweep2_scalar_loop:
    cmp %r15, %rax
    jg .Lsweep2_row_done

    movsd (%rcx, %rax, 8), %xmm1
    movsd (%rdx, %rax, 8), %xmm2
    movsd (%rsi, %rax, 8), %xmm3
    movsd -8(%rcx, %rax, 8), %xmm4
    movsd 8(%rcx, %rax, 8), %xmm5

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdi, %rax, 8)

    inc %rax
    jmp .Lsweep2_scalar_loop

.Lsweep2_row_done:
    inc %r11
    cmp %r15, %r11
    jle .Lsweep2_row_loop

    # ---------------------------------------------------------
    # End of two sweeps, decrement tsteps counter
    # ---------------------------------------------------------
    dec %rbp
    jnz .Louter_loop

.Lend:
    # Clean up upper YMM state before returning
    vzeroupper

    # Epilogue: restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size jacobi2d, .-jacobi2d
