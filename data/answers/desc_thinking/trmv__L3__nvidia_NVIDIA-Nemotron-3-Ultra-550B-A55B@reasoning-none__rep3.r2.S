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

.L_outer:
    # Vector accumulator for 4 partial sums
    vxorpd %ymm0, %ymm0, %ymm0

    # Number of elements in this row = i + 1
    leaq 1(%rbx), %r8        # r8 = i + 1
    # Number of full 4-element chunks
    movq %r8, %r9
    shrq $2, %r9             # r9 = (i + 1) / 4
    testq %r9, %r9
    jz .L_scalar_only

    # Pointers for vector loop
    movq %r15, %r10          # r10 = L row pointer (byte address)
    movq %r13, %r11          # r11 = x pointer (byte address)
    xorq %r8, %r8            # chunk counter = 0

.L_vec:
    vmovupd (%r10), %ymm1    # Load 4 doubles from L
    vmovupd (%r11), %ymm2    # Load 4 doubles from x
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %r10           # Advance by 4 * 8 = 32 bytes
    addq $32, %r11
    incq %r8
    cmpq %r9, %r8
    jb .L_vec

    # Horizontal reduction of ymm0 -> xmm0 (low 64 bits hold total)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L_scalar_only:
    # r10, r11 now point to the first unprocessed element (if any)
    # Remaining count = (i+1) - 4*r9
    leaq (%r9,%r9,2), %r8    # r8 = r9*3
    addq %r9, %r8            # r8 = r9*4 = processed elements
    movq %rbx, %r9
    incq %r9                 # r9 = i+1
    subq %r8, %r9            # r9 = remaining elements
    testq %r9, %r9
    jz .L_store

    vmovapd %xmm0, %xmm3     # scalar accumulator in xmm3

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
    vmovsd %xmm0, (%r14)     # y[i] = sum

    # Advance to next row: row_ptr += n * 8
    leaq (%r15,%rbp,8), %r15
    addq $8, %r14            # y++

    incq %rbx                # i++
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
