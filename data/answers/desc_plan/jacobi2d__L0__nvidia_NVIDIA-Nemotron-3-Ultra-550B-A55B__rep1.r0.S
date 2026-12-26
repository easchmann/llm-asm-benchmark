.section .rodata
.align 8
.LC0:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12           # r12 = tsteps
    movq %rsi, %r13           # r13 = n
    movq %rdx, %r14           # r14 = A (base)
    movq %rcx, %r15           # r15 = B (base)

    # Compute loop invariants
    leaq -2(%r13), %r11       # r11 = n_minus_2 = n - 2
    movq %r13, %r8
    shlq $3, %r8              # r8 = row_stride = n * 8 (bytes)
    movq %r11, %rbp
    shrq $2, %rbp             # rbp = vec_count = (n-2) / 4
    # r10 (rem) will be computed per phase from r11

    # Broadcast constant 0.2 to ymm6
    vbroadcastsd .LC0(%rip), %ymm6

    # ============================================================
    # Outer loop over tsteps
    # ============================================================
.L_outer_loop:

    # ------------------------------------------------------------
    # Phase 1: Update B from A
    # src_base = r14 (A), dst_base = r15 (B)
    # ------------------------------------------------------------
    leaq (%r14, %r8), %rax        # rax = row_src (i=1)
    movq %r14, %rcx               # rcx = row_src_prev (i=0)
    leaq (%r14, %r8, 2), %rdx     # rdx = row_src_next (i=2)
    leaq (%r15, %r8), %rsi        # rsi = row_dst (i=1)
    movq $1, %rbx                 # rbx = row index i = 1

.L_row_loop_1:
    movq $8, %r9                  # r9 = column byte offset (j=1)
    movq %rbp, %rdi               # rdi = vector loop counter
    movq %r11, %r10
    andq $3, %r10                 # r10 = remainder count = (n-2) % 4

    testq %rdi, %rdi
    jz .L_rem_loop_1_entry

.L_vec_loop_1:
    vmovupd (%rax, %r9), %ymm0            # cur
    vmovupd -8(%rax, %r9), %ymm1          # left
    vmovupd 8(%rax, %r9), %ymm2           # right
    vmovupd (%rcx, %r9), %ymm3            # up
    vmovupd (%rdx, %r9), %ymm4            # down

    vaddpd %ymm1, %ymm0, %ymm5
    vaddpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmulpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi, %r9)

    addq $32, %r9
    decq %rdi
    jnz .L_vec_loop_1

.L_rem_loop_1_entry:
    testq %r10, %r10
    jz .L_end_rem_1

.L_rem_loop_1:
    vmovsd (%rax, %r9), %xmm0
    vmovsd -8(%rax, %r9), %xmm1
    vmovsd 8(%rax, %r9), %xmm2
    vmovsd (%rcx, %r9), %xmm3
    vmovsd (%rdx, %r9), %xmm4

    vaddsd %xmm1, %xmm0, %xmm5
    vaddsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%rsi, %r9)

    addq $8, %r9
    decq %r10
    jnz .L_rem_loop_1

.L_end_rem_1:
    # Advance to next row
    addq %r8, %rax
    addq %r8, %rcx
    addq %r8, %rdx
    addq %r8, %rsi
    incq %rbx
    cmpq %r11, %rbx
    jle .L_row_loop_1

    # ------------------------------------------------------------
    # Phase 2: Update A from B
    # src_base = r15 (B), dst_base = r14 (A)
    # ------------------------------------------------------------
    leaq (%r15, %r8), %rax        # rax = row_src (i=1)
    movq %r15, %rcx               # rcx = row_src_prev (i=0)
    leaq (%r15, %r8, 2), %rdx     # rdx = row_src_next (i=2)
    leaq (%r14, %r8), %rsi        # rsi = row_dst (i=1)
    movq $1, %rbx                 # rbx = row index i = 1

.L_row_loop_2:
    movq $8, %r9                  # r9 = column byte offset (j=1)
    movq %rbp, %rdi               # rdi = vector loop counter
    movq %r11, %r10
    andq $3, %r10                 # r10 = remainder count

    testq %rdi, %rdi
    jz .L_rem_loop_2_entry

.L_vec_loop_2:
    vmovupd (%rax, %r9), %ymm0
    vmovupd -8(%rax, %r9), %ymm1
    vmovupd 8(%rax, %r9), %ymm2
    vmovupd (%rcx, %r9), %ymm3
    vmovupd (%rdx, %r9), %ymm4

    vaddpd %ymm1, %ymm0, %ymm5
    vaddpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmulpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi, %r9)

    addq $32, %r9
    decq %rdi
    jnz .L_vec_loop_2

.L_rem_loop_2_entry:
    testq %r10, %r10
    jz .L_end_rem_2

.L_rem_loop_2:
    vmovsd (%rax, %r9), %xmm0
    vmovsd -8(%rax, %r9), %xmm1
    vmovsd 8(%rax, %r9), %xmm2
    vmovsd (%rcx, %r9), %xmm3
    vmovsd (%rdx, %r9), %xmm4

    vaddsd %xmm1, %xmm0, %xmm5
    vaddsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%rsi, %r9)

    addq $8, %r9
    decq %r10
    jnz .L_rem_loop_2

.L_end_rem_2:
    addq %r8, %rax
    addq %r8, %rcx
    addq %r8, %rdx
    addq %r8, %rsi
    incq %rbx
    cmpq %r11, %rbx
    jle .L_row_loop_2

    # Next time step
    decq %r12
    jnz .L_outer_loop

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size jacobi2d, .-jacobi2d
