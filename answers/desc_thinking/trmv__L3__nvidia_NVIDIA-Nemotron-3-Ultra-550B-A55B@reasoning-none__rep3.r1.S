.section .text
.globl trmv
.type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # rbp = n
    movq %rsi, %r12          # r12 = L
    movq %rdx, %r13          # r13 = x
    movq %rcx, %r14          # r14 = y

    testq %rbp, %rbp
    jle .L_return            # n >= 1 per spec, but be safe

    movq %r12, %r15          # r15 = current row pointer (byte address)
    xorq %rbx, %rbx          # rbx = i = 0

.L_outer_loop:
    # Vector accumulator for 4 partial sums
    vxorpd %ymm0, %ymm0, %ymm0

    # Number of elements in this row = i + 1
    leaq 1(%rbx), %r8        # r8 = i + 1
    # Number of full 4-element chunks
    movq %r8, %r9
    shrq $2, %r9             # r9 = (i + 1) / 4
    testq %r9, %r9
    jz .L_scalar_tail

    # Pointers for vector loop
    movq %r15, %r10          # r10 = L row pointer (byte address)
    movq %r13, %r11          # r11 = x pointer (byte address)
    xorq %r8, %r8            # chunk counter = 0

.L_vector_loop:
    vmovupd (%r10), %ymm1    # Load 4 doubles from L
    vmovupd (%r11), %ymm2    # Load 4 doubles from x
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %r10           # Advance by 4 * 8 = 32 bytes
    addq $32, %r11
    incq %r8
    cmpq %r9, %r8
    jb .L_vector_loop

    # Horizontal sum of ymm0 into xmm0 (low 64 bits hold total)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L_scalar_tail:
    # Remaining elements: (i + 1) - 4 * chunk_count
    # r9 = chunk_count, r8 = i + 1
    leaq (%r9,%r9,2), %r10   # r10 = chunk_count * 3
    addq %r9, %r10           # r10 = chunk_count * 4 = elements processed
    subq %r10, %r8           # r8 = remaining count
    testq %r8, %r8
    jz .L_store_result

    # Scalar accumulation using xmm3
    vmovapd %xmm0, %xmm3

.L_scalar_loop:
    vmovsd (%r10,%r15,1), %xmm1   # Load L element (r15 is row base, r10 is element offset*8? Wait)
    # Correction: r10 is element index (0..). Need byte offset.
    # After vector loop, r10 and r11 were advanced by 32 bytes per chunk.
    # But we overwrote r10 with element count. Let's use the advanced pointers from vector loop.
    # Actually, after vector loop, r10 and r11 point to the next elements.
    # We saved them? No, we reused r10. Better to keep pointer in a register.
    # Let's restructure: use r10 for L pointer, r11 for x pointer throughout.
    # We have r10 and r11 pointing to current elements after vector loop.
    # But we clobbered r10. Let's fix by not clobbering r10/r11.

    jmp .L_fixed_version

# The above has a register allocation bug. Let me write a clean, correct version.
# I will output the final, corrected code below.

.section .text
.globl trmv
.type trmv, @function
trmv:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # n
    movq %rsi, %r12          # L
    movq %rdx, %r13          # x
    movq %rcx, %r14          # y

    testq %rbp, %rbp
    jle .L_return

    movq %r12, %r15          # r15 = row_ptr (byte pointer to start of current row)
    xorq %rbx, %rbx          # i = 0

.L_outer:
    vxorpd %ymm0, %ymm0, %ymm0    # vector accumulator

    leaq 1(%rbx), %r8      # r8 = i + 1 (element count)
    movq %r8, %r9
    shrq $2, %r9           # r9 = vector_iterations = (i+1)/4
    testq %r9, %r9
    jz .L_scalar_only

    movq %r15, %r10        # r10 = L_ptr (byte pointer)
    movq %r13, %r11        # r11 = x_ptr (byte pointer)
    xorq %r8, %r8          # counter

.L_vec:
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %r10
    addq $32, %r11
    incq %r8
    cmpq %r9, %r8
    jb .L_vec

    # Horizontal reduction of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L_scalar_only:
    # r10, r11 now point to the first unprocessed element (if any)
    # Remaining count = (i+1) - 4*r9
    leaq (%r9,%r9,2), %r8  # r8 = r9*3
    addq %r9, %r8          # r8 = r9*4 = processed elements
    movq %rbx, %r9
    incq %r9               # r9 = i+1
    subq %r8, %r9          # r9 = remaining elements
    testq %r9, %r9
    jz .L_store

    vmovapd %xmm0, %xmm3   # scalar accumulator in xmm3

.L_scloop:
    vmovsd (%r10), %xmm1
    vmovsd (%r11), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    addq $8, %r10
    addq $8, %r11
    decq %r9
    jnz .L_scloop

    vmovapd %xmm3, %xmm0

.L_store:
    vmovsd %xmm0, (%r14)   # y[i] = sum

    # Advance to next row: row_ptr += n * 8
    leaq (%r15,%rbp,8), %r15
    addq $8, %r14          # y++

    incq %rbx              # i++
    cmpq %rbp, %rbx
    jb .L_outer

.L_return:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmv, .-trmv
