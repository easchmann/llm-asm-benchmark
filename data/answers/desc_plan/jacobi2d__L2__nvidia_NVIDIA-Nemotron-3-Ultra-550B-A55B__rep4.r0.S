.section .rodata
.align 32
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers and allocate locals
    # ------------------------------------------------------------
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp            # 16 bytes for next_row and store_row

    # ------------------------------------------------------------
    # Load arguments into callee-saved registers
    # ------------------------------------------------------------
    mov     %rdi, %r15           # tsteps
    mov     %rsi, %r14           # n
    mov     %rdx, %r12           # A base
    mov     %rcx, %r13           # B base

    # Compute stride = n * 8 (bytes per row)
    lea     (%r14,%r14,4), %rbx  # n * 5
    lea     (%rbx,%rbx,1), %rbx  # n * 10
    lea     (%rbx,%rbx,1), %rbx  # n * 20
    lea     (%rbx,%rbx,1), %rbx  # n * 40
    # Actually simpler: shift left 3 (multiply by 8)
    mov     %r14, %rbx
    shl     $3, %rbx             # stride = n * 8

    # Broadcast 0.2 into ymm5
    vbroadcastsd const_0_2(%rip), %ymm5

    # Precompute vector and remainder counts per row
    # interior_cols = n - 2
    mov     %r14, %r8
    sub     $2, %r8              # r8 = n - 2
    mov     %r8, %r9
    shr     $2, %r8              # vec_count = (n-2) / 4
    and     $3, %r9              # rem_count = (n-2) % 4

    # ============================================================
    # Outer time-step loop
    # ============================================================
.time_step_loop:
    # ------------------------------------------------------------
    # Sweep 1: B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j])
    # ------------------------------------------------------------
    # Initialize row pointers for sweep 1
    mov     %r12, %rbp           # A_prev = A_base (row 0)
    lea     (%r12,%rbx), %r11    # A_curr = A_base + stride (row 1)
    lea     (%r11,%rbx), %rax    # A_next = A_base + 2*stride (row 2)
    mov     %rax, (%rsp)         # save A_next
    lea     (%r13,%rbx), %rax    # B_curr = B_base + stride (row 1)
    mov     %rax, 8(%rsp)        # save B_curr (store_row)
    mov     %r8, %rcx            # row_counter = n - 2

.sweep1_row_loop:
    # Compute per-row displacements (relative to A_curr in r11)
    mov     %rbp, %rdx
    sub     %r11, %rdx           # diff_up = A_prev - A_curr
    mov     (%rsp), %rsi
    sub     %r11, %rsi           # diff_down = A_next - A_curr
    mov     8(%rsp), %rdi
    sub     %r11, %rdi           # diff_store = B_curr - A_curr

    # Center pointer = A_curr + 8 (first interior column j=1)
    lea     8(%r11), %rax

    # Vector column loop
    test    %r8, %r8
    jz      .sweep1_remainder
    mov     %r8, %r10            # inner_vec_count

.sweep1_vec_loop:
    # Load 5 vectors
    vmovupd (%rax), %ymm0                # center
    vmovupd -8(%rax), %ymm1              # left
    vmovupd 8(%rax), %ymm2               # right
    vmovupd (%rax,%rdx), %ymm3           # up
    vmovupd (%rax,%rsi), %ymm4           # down

    # Sum: center + left + right + up + down
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm5, %ymm0, %ymm0

    # Store to B_curr
    vmovupd %ymm0, (%rax,%rdi)

    add     $32, %rax            # advance by 4 doubles (32 bytes)
    dec     %r10
    jnz     .sweep1_vec_loop

.sweep1_remainder:
    test    %r9, %r9
    jz      .sweep1_advance_row
    mov     %r9, %r10            # inner_rem_count

.sweep1_rem_loop:
    # Scalar loads
    vmovsd  (%rax), %xmm0        # center
    vmovsd  -8(%rax), %xmm1      # left
    vmovsd  8(%rax), %xmm2       # right
    vmovsd  (%rax,%rdx), %xmm3   # up
    vmovsd  (%rax,%rsi), %xmm4   # down

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    vmulsd  %xmm5, %xmm0, %xmm0  # xmm5 is low 64 bits of ymm5

    vmovsd  %xmm0, (%rax,%rdi)

    add     $8, %rax
    dec     %r10
    jnz     .sweep1_rem_loop

.sweep1_advance_row:
    # Advance row pointers for next row
    mov     %r11, %rbp           # A_prev = A_curr
    mov     (%rsp), %r11         # A_curr = A_next
    add     %rbx, (%rsp)         # A_next += stride
    add     %rbx, 8(%rsp)        # B_curr += stride
    dec     %rcx
    jnz     .sweep1_row_loop

    # ------------------------------------------------------------
    # Sweep 2: A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i-1,j] + B[i+1,j])
    # ------------------------------------------------------------
    # Initialize row pointers for sweep 2 (swap A <-> B roles)
    mov     %r13, %rbp           # B_prev = B_base (row 0)
    lea     (%r13,%rbx), %r11    # B_curr = B_base + stride (row 1)
    lea     (%r11,%rbx), %rax    # B_next = B_base + 2*stride (row 2)
    mov     %rax, (%rsp)         # save B_next
    lea     (%r12,%rbx), %rax    # A_curr = A_base + stride (row 1)
    mov     %rax, 8(%rsp)        # save A_curr (store_row)
    mov     %r8, %rcx            # row_counter = n - 2

.sweep2_row_loop:
    # Compute per-row displacements (relative to B_curr in r11)
    mov     %rbp, %rdx
    sub     %r11, %rdx           # diff_up = B_prev - B_curr
    mov     (%rsp), %rsi
    sub     %r11, %rsi           # diff_down = B_next - B_curr
    mov     8(%rsp), %rdi
    sub     %r11, %rdi           # diff_store = A_curr - B_curr

    # Center pointer = B_curr + 8
    lea     8(%r11), %rax

    # Vector column loop
    test    %r8, %r8
    jz      .sweep2_remainder
    mov     %r8, %r10

.sweep2_vec_loop:
    vmovupd (%rax), %ymm0                # center
    vmovupd -8(%rax), %ymm1              # left
    vmovupd 8(%rax), %ymm2               # right
    vmovupd (%rax,%rdx), %ymm3           # up
    vmovupd (%rax,%rsi), %ymm4           # down

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vmulpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%rax,%rdi)

    add     $32, %rax
    dec     %r10
    jnz     .sweep2_vec_loop

.sweep2_remainder:
    test    %r9, %r9
    jz      .sweep2_advance_row
    mov     %r9, %r10

.sweep2_rem_loop:
    vmovsd  (%rax), %xmm0
    vmovsd  -8(%rax), %xmm1
    vmovsd  8(%rax), %xmm2
    vmovsd  (%rax,%rdx), %xmm3
    vmovsd  (%rax,%rsi), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    vmulsd  %xmm5, %xmm0, %xmm0

    vmovsd  %xmm0, (%rax,%rdi)

    add     $8, %rax
    dec     %r10
    jnz     .sweep2_rem_loop

.sweep2_advance_row:
    mov     %r11, %rbp           # B_prev = B_curr
    mov     (%rsp), %r11         # B_curr = B_next
    add     %rbx, (%rsp)         # B_next += stride
    add     %rbx, 8(%rsp)        # A_curr += stride
    dec     %rcx
    jnz     .sweep2_row_loop

    # ------------------------------------------------------------
    # Decrement tsteps and loop
    # ------------------------------------------------------------
    dec     %r15
    jnz     .time_step_loop

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size jacobi2d, .-jacobi2d
