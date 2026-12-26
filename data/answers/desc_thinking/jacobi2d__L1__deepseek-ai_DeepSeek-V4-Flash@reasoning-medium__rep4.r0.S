.section .rodata
.LC0_2: .double 0.2

.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # Prologue: save callee‑saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12        # tsteps
    movq %rsi, %rbp        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # B

    # row_stride = n * 8 (bytes)
    movq %rbp, %r13
    shlq $3, %r13

    # interior_cols = n - 2
    movq %rbp, %r8
    subq $2, %r8

    # vec_count = (n-2) / 4   (number of full 4‑double vector groups)
    movq %r8, %rax
    movq $4, %rbx
    xorl %edx, %edx
    divq %rbx                # rax = vec_count, rdx = remainder
    movq %rax, %rbx

    # Load constants
    vbroadcastsd .LC0_2(%rip), %ymm15   # vector 0.2
    movsd .LC0_2(%rip), %xmm14          # scalar 0.2

    # ============================== tsteps loop ==============================
.Ltstep_loop:
    testq %r12, %r12
    jz .Lend

    # ---------------- Pass 1: B = 0.2 * stencil(A) ----------------
    movq $1, %r9               # i = 1
.LB_outer_i:
    cmp %r8, %r9               # while i <= n-2
    jg .LB_outer_done

    # Compute row offsets
    movq %r9, %rax
    imulq %r13, %rax           # i * row_stride

    # A_prev = A + (i-1)*row_stride
    movq %r14, %rsi
    addq %rax, %rsi
    subq %r13, %rsi
    # A_curr = A + i*row_stride
    movq %r14, %rdi
    addq %rax, %rdi
    # A_next = A + (i+1)*row_stride
    movq %r14, %rdx
    addq %rax, %rdx
    addq %r13, %rdx
    # B_curr = B + i*row_stride
    movq %r15, %rcx
    addq %rax, %rcx

    # Point to column 1 (byte offset 8)
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    addq $8, %rcx

    # Vector loop over interior columns
    movq %rbx, %r10            # vec_count
    testq %r10, %r10
    jz .LB_scalar_prep
.LB_vec_loop:
    vmovupd (%rdi), %ymm0      # A[i][j..j+3]
    vmovupd -8(%rdi), %ymm1    # A[i][j-1..j+2]
    vmovupd 8(%rdi), %ymm2     # A[i][j+1..j+4]
    vmovupd (%rsi), %ymm3      # A[i-1][j..j+3]
    vmovupd (%rdx), %ymm4      # A[i+1][j..j+3]

    vaddpd %ymm0, %ymm3, %ymm0
    vaddpd %ymm0, %ymm4, %ymm0
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm2, %ymm0
    vmulpd %ymm0, %ymm15, %ymm0
    vmovupd %ymm0, (%rcx)      # B[i][j..j+3]

    addq $32, %rsi
    addq $32, %rdi
    addq $32, %rdx
    addq $32, %rcx
    decq %r10
    jnz .LB_vec_loop

.LB_scalar_prep:
    # rem = (n-2) - vec_count*4
    movq %rbp, %rax
    subq $2, %rax
    movq %rbx, %r11
    shlq $2, %r11
    subq %r11, %rax            # rem
    testq %rax, %rax
    jz .LB_row_done

    # end_ptr = current rdi + rem*8
    shlq $3, %rax              # rem*8
    movq %rdi, %r11
    addq %rax, %r11            # r11 = end pointer

.LB_scalar_loop:
    cmp %r11, %rdi
    jge .LB_scalar_done

    vmovsd (%rdi), %xmm0       # A[i][j]
    vaddsd -8(%rdi), %xmm0, %xmm0
    vaddsd 8(%rdi), %xmm0, %xmm0
    vaddsd (%rsi), %xmm0, %xmm0
    vaddsd (%rdx), %xmm0, %xmm0
    vmulsd %xmm0, %xmm14, %xmm0
    vmovsd %xmm0, (%rcx)       # B[i][j]

    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    addq $8, %rcx
    jmp .LB_scalar_loop
.LB_scalar_done:
.LB_row_done:
    incq %r9
    jmp .LB_outer_i
.LB_outer_done:

    # ---------------- Pass 2: A = 0.2 * stencil(B) ----------------
    movq $1, %r9               # i = 1
.LA_outer_i:
    cmp %r8, %r9               # while i <= n-2
    jg .LA_outer_done

    movq %r9, %rax
    imulq %r13, %rax           # i * row_stride

    # B_prev = B + (i-1)*row_stride
    movq %r15, %rsi
    addq %rax, %rsi
    subq %r13, %rsi
    # B_curr = B + i*row_stride
    movq %r15, %rdi
    addq %rax, %rdi
    # B_next = B + (i+1)*row_stride
    movq %r15, %rdx
    addq %rax, %rdx
    addq %r13, %rdx
    # A_curr = A + i*row_stride
    movq %r14, %rcx
    addq %rax, %rcx

    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    addq $8, %rcx

    # Vector loop
    movq %rbx, %r10
    testq %r10, %r10
    jz .LA_scalar_prep
.LA_vec_loop:
    vmovupd (%rdi), %ymm0      # B[i][j..j+3]
    vmovupd -8(%rdi), %ymm1    # B[i][j-1..j+2]
    vmovupd 8(%rdi), %ymm2     # B[i][j+1..j+4]
    vmovupd (%rsi), %ymm3      # B[i-1][j..j+3]
    vmovupd (%rdx), %ymm4      # B[i+1][j..j+3]

    vaddpd %ymm0, %ymm3, %ymm0
    vaddpd %ymm0, %ymm4, %ymm0
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm2, %ymm0
    vmulpd %ymm0, %ymm15, %ymm0
    vmovupd %ymm0, (%rcx)      # A[i][j..j+3]

    addq $32, %rsi
    addq $32, %rdi
    addq $32, %rdx
    addq $32, %rcx
    decq %r10
    jnz .LA_vec_loop

.LA_scalar_prep:
    # rem = (n-2) - vec_count*4
    movq %rbp, %rax
    subq $2, %rax
    movq %rbx, %r11
    shlq $2, %r11
    subq %r11, %rax            # rem
    testq %rax, %rax
    jz .LA_row_done

    shlq $3, %rax              # rem*8
    movq %rdi, %r11
    addq %rax, %r11            # end pointer

.LA_scalar_loop:
    cmp %r11, %rdi
    jge .LA_scalar_done

    vmovsd (%rdi), %xmm0       # B[i][j]
    vaddsd -8(%rdi), %xmm0, %xmm0
    vaddsd 8(%rdi), %xmm0, %xmm0
    vaddsd (%rsi), %xmm0, %xmm0
    vaddsd (%rdx), %xmm0, %xmm0
    vmulsd %xmm0, %xmm14, %xmm0
    vmovsd %xmm0, (%rcx)       # A[i][j]

    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    addq $8, %rcx
    jmp .LA_scalar_loop
.LA_scalar_done:
.LA_row_done:
    incq %r9
    jmp .LA_outer_i
.LA_outer_done:

    # Decrement tsteps and continue
    decq %r12
    jmp .Ltstep_loop

.Lend:
    vzeroupper
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
