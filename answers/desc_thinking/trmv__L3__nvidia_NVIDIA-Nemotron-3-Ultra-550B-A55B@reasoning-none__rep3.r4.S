.section .text
.globl trmv
.type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64 ABI:
# rdi = n, rsi = L, rdx = x, rcx = y
# Callee-saved: rbx, rbp, r12-r15

trmv:
    # Prologue: Save callee-saved registers we intend to use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register Assignment:
    # r12 = n (loop bound)
    # r13 = L (matrix base)
    # r14 = x (vector base)
    # r15 = y (output base)
    # rbx = i (row index)
    # rbp = row_ptr (current row start address in L)

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = L
    movq %rdx, %r14          # r14 = x
    movq %rcx, %r15          # r15 = y

    testq %r12, %r12
    jle .L_return            # n >= 1 guaranteed, but safe check

    xorq %rbx, %rbx          # i = 0
    movq %r13, %rbp          # row_ptr = L (start of row 0)

.L_outer_loop:
    # --- Inner Loop: Compute dot product of row i (length i+1) with x ---
    # Accumulator in ymm0 (4 doubles)
    vxorpd %ymm0, %ymm0, %ymm0

    # rcx = element count for this row = i + 1
    leaq 1(%rbx), %rcx

    # rax = number of 4-element vectors
    movq %rcx, %rax
    shrq $2, %rax            # rax = (i+1) / 4
    testq %rax, %rax
    jz .L_scalar_loop        # Skip vector loop if count < 4

    # Vector Loop
    # rsi = L element pointer (start of row)
    # rdi = x element pointer
    movq %rbp, %rsi
    movq %r14, %rdi
    xorq %rdx, %rdx          # vector index = 0

.L_vector_loop:
    vmovupd (%rsi), %ymm1    # Load 4 doubles from L
    vmovupd (%rdi), %ymm2    # Load 4 doubles from x
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi           # Advance 4 * 8 bytes
    addq $32, %rdi
    incq %rdx
    cmpq %rax, %rdx
    jb .L_vector_loop

    # Horizontal reduction of ymm0 -> xmm0 (sum in low 64 bits)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Setup pointers for scalar remainder loop
    # rsi, rdi already point to next unprocessed element
    # Calculate remainder count: rcx - 4*rax
    leaq (%rax,%rax,2), %rdx # rdx = 3*rax
    addq %rax, %rdx          # rdx = 4*rax
    subq %rdx, %rcx          # rcx = remainder count
    jz .L_store_result

.L_scalar_loop:
    # If vector loop skipped, initialize pointers and remainder count
    # rsi = row_ptr, rdi = x, rcx = i+1
    cmpq %rbp, %rsi          # Check if vector loop ran (rsi != row_ptr)
    jne .L_scalar_exec       # Vector loop ran, pointers are ready
    movq %rbp, %rsi          # Vector loop skipped: rsi = row_ptr
    movq %r14, %rdi          # rdi = x
    # rcx already holds i+1

.L_scalar_exec:
    # Scalar accumulator in xmm3 (low 64 bits)
    # If vector loop ran, xmm0 has partial sum. Move to xmm3.
    # If vector loop skipped, xmm0 is 0.
    vmovapd %xmm0, %xmm3

.L_scalar_loop_body:
    testq %rcx, %rcx
    jz .L_store_result
    vmovsd (%rsi), %xmm1
    vmovsd (%rdi), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .L_scalar_loop_body

.L_store_result:
    # Store result (low 64 bits of xmm3) to y[i]
    vmovsd %xmm3, (%r15)

    # --- Advance to next row ---
    # row_ptr += n * 8
    leaq (%rbp,%r12,8), %rbp
    # y += 8
    addq $8, %r15
    # i++
    incq %rbx
    cmpq %r12, %rbx
    jb .L_outer_loop

.L_return:
    # Epilogue: Restore registers in reverse order
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmv, .-trmv
