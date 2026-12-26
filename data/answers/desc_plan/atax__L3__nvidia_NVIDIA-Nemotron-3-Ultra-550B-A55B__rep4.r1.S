.file "atax.S"
.text
.globl atax
.type atax, @function

atax:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments to callee-saved registers
    movq %rdi, %r13          # r13 = m
    movq %rsi, %r14          # r14 = n
    movq %rdx, %r15          # r15 = A (base)
    movq %rcx, %rbp          # rbp = x (base)
    # r8 = y (base), r9 = tmp (base) remain in caller-saved registers

    # Compute stride = n * 8 bytes
    movq %r14, %r12
    salq $3, %r12            # r12 = stride = n * 8

    # Compute n4 = n & ~3 (largest multiple of 4 <= n)
    movq %r14, %r11
    andq $-4, %r11           # r11 = n4

    # Initialize row_ptr = A for first pass
    movq %r15, %rdi          # rdi = row_ptr
    xorq %rbx, %rbx          # rbx = i = 0

    # ------------------------------------------------------------
    # Step 1: tmp = A * x
    # ------------------------------------------------------------
.Louter1:
    # Clear 4 partial sums in ymm0
    vxorpd %ymm0, %ymm0, %ymm0

    # Vectorized inner loop: j = 0 .. n4-1 step 4
    xorq %rcx, %rcx          # rcx = j = 0
.Linner1_vec:
    vmovupd (%rdi,%rcx,8), %ymm1      # load A[i, j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm2      # load x[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm3        # ymm3 = ymm1 * ymm2
    vaddpd %ymm3, %ymm0, %ymm0        # ymm0 += ymm3
    addq $4, %rcx
    cmpq %r11, %rcx
    jne .Linner1_vec

    # Horizontal reduction of ymm0 -> xmm0 (sum of 4 lanes)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] = total sum

    # Scalar remainder loop: j = n4 .. n-1
.Lrem1:
    cmpq %r14, %rcx
    jge .Lrem1_done
    movsd (%rdi,%rcx,8), %xmm1
    mulsd (%rbp,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .Lrem1
.Lrem1_done:

    # Store result to tmp[i]
    movsd %xmm0, (%r9,%rbx,8)

    # Advance to next row
    incq %rbx
    addq %r12, %rdi          # row_ptr += stride
    cmpq %r13, %rbx
    jne .Louter1

    # ------------------------------------------------------------
    # Step 2: y = A^T * tmp
    # ------------------------------------------------------------
    # Zero y array (vectorized + scalar remainder)
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx          # rcx = j = 0
.Lzero_vec:
    cmpq %r11, %rcx
    jge .Lzero_rem
    vmovupd %ymm0, (%r8,%rcx,8)
    addq $4, %rcx
    jmp .Lzero_vec
.Lzero_rem:
    cmpq %r14, %rcx
    jge .Lzero_done
    movq $0, (%r8,%rcx,8)
    incq %rcx
    jmp .Lzero_rem
.Lzero_done:

    # Reset row_ptr = A and i = 0 for second pass
    movq %r15, %rdi
    xorq %rbx, %rbx

.Louter2:
    # Load tmp[i] and broadcast to all 4 lanes of ymm3
    vmovsd (%r9,%rbx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Vectorized inner loop: j = 0 .. n4-1 step 4
    xorq %rcx, %rcx
.Linner2_vec:
    cmpq %r11, %rcx
    jge .Lrem2
    vmovupd (%rdi,%rcx,8), %ymm1      # load A[i, j..j+3]
    vmovupd (%r8,%rcx,8), %ymm2       # load y[j..j+3]
    vmulpd %ymm1, %ymm3, %ymm4        # ymm4 = ymm1 * ymm3
    vaddpd %ymm4, %ymm2, %ymm2        # ymm2 += ymm4
    vmovupd %ymm2, (%r8,%rcx,8)       # store back to y
    addq $4, %rcx
    jmp .Linner2_vec

    # Scalar remainder loop: j = n4 .. n-1
.Lrem2:
    cmpq %r14, %rcx
    jge .Lrem2_done
    movsd (%rdi,%rcx,8), %xmm1        # A[i,j]
    mulsd %xmm3, %xmm1                # * tmp[i] (low 64 bits of xmm3)
    addsd (%r8,%rcx,8), %xmm1         # + y[j]
    movsd %xmm1, (%r8,%rcx,8)         # store y[j]
    incq %rcx
    jmp .Lrem2
.Lrem2_done:

    # Advance to next row
    incq %rbx
    addq %r12, %rdi
    cmpq %r13, %rbx
    jne .Louter2

    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size atax, .-atax
