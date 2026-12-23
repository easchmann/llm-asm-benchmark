    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V x86-64 calling convention:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Save alpha and beta since we'll clobber xmm registers
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp          # space for alpha (16 bytes) + beta (16 bytes)

    movaps [rbp-8],  %xmm0   # alpha
    movaps [rbp-24], %xmm1   # beta

    # Set up registers
    movq %rdi, %r10       # n
    movq %rsi, %r11       # A base pointer
    movq %rdx, %r12       # B base pointer
    movq %rcx, %r13       # tmp
    movq %r8,  %r14       # x
    movq %r9,  %r15       # y

    # rax = n & ~3 (vector portion length)
    movq %r10, %rax
    andq $-4, %rax         # rax = n & ~3

    # Outer loop over rows
    xorl %ecx, %ecx        # i = 0

.Lrow_loop:
    # For row i, pointers to A[i][*] and B[i][*]
    # row_offset = i * n * 8
    movq %r10, %rax
    imulq %rcx, %rax       # rax = n * i
    leaq (, %rax, 8), %rax # rax = n * i * 8

    leaq (%r11, %rax), %rbx  # rbx = A + row_offset
    leaq (%r12, %rax), %r12  # r12 = B + row_offset

    # Clear accumulators
    vpxor %ymm2, %ymm2, %ymm2   # ymm2 = A sum
    vpxor %ymm3, %ymm3, %ymm3   # ymm3 = B sum

    # Vector portion: j from 0 to (n & ~3), step 4
    xorl %r8d, %r8d      # j = 0

.Lvec_loop:
    cmpq %rax, %r8
    jge .Lvec_done

    # Load x[j..j+3] into ymm4
    vmovupd (%r14, %r8, 8), %ymm4

    # Load A row[j..j+3]
    vmovupd (%rbx, %r8, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # Load B row[j..j+3]
    vmovupd (%r12, %r8, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %r8
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar sum
    # ymm2 = [d0, d1, d2, d3]
    # Move upper 128 bits to xmm4, add to lower
    vmovdqu128 %ymm2, %xmm4
    # That's not right. Let me use vpermilps or just extract properly.
    # Use vextractf128 with correct syntax: vextractf128 $1, %ymm2, %xmm4
    # But that might not work. Let me use a different approach.
    # Actually, in AT&T syntax, vextractf128 is: vextractf128 $imm, %ymmsrc, %xmmdest
    # Let me try that.

    # First, let me clear xmm4
    vpxor %xmm4, %xmm4, %xmm4

    # Extract upper 128 bits of ymm2 into xmm4
    # In AT&T syntax: vextractf128 $1, %ymm2, %xmm4
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2

    # Now reduce xmm2: add upper 64 to lower 64
    # Use movhlps to move upper to lower
    movhlps %xmm2, %xmm2
    vaddpd %xmm2, %xmm2, %xmm2
    # Now xmm2 low = sum of all 4

    # Reduce ymm3 to scalar sum
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    movhlps %xmm3, %xmm3
    vaddpd %xmm3, %xmm3, %xmm3
    # Now xmm3 low = sum of all 4

    # Scalar portion: j from (n & ~3) to n-1
    movq %r10, %rax
    andq $-4, %rax         # rax = n & ~3

.Lscalar_loop:
    cmpq %r10, %rax
    jge .Lscalar_done

    # offset = rax * 8
    leaq (%r14, %rax, 8), %r8    # r8 = x + rax*8
    leaq (%rbx, %rax, 8), %r9    # r9 = A_row + rax*8
    leaq (%r12, %rax, 8), %r10   # r10 = B_row + rax*8

    # A[i][j] * x[j]
    vmovsd (%r9), %xmm4
    vmovsd (%r8), %xmm5
    vmulpd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2

    # B[i][j] * x[j]
    vmovsd (%r10), %xmm4
    vmovsd (%r8), %xmm5
    vmulpd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3

    addq $1, %rax
    jmp .Lscalar_loop

.Lscalar_done:
    # xmm2 = A sum, xmm3 = B sum
    # tmp[i] = xmm2
    leaq (%r13, %rcx, 8), %r8
    movsd %xmm2, (%r8)

    # y[i] = alpha * xmm2 + beta * xmm3
    # Load alpha and beta from stack
    movsd [rbp-8],  %xmm4     # alpha
    movsd [rbp-24], %xmm5     # beta

    vmulpd %xmm4, %xmm2, %xmm4   # alpha * A_sum
    vmulpd %xmm5, %xmm3, %xmm5   # beta * B_sum
    vaddpd %xmm5, %xmm4, %xmm4   # result

    leaq (%r15, %rcx, 8), %r8
    movsd %xmm4, (%r8)

    # Next row
    incq %rcx
    cmpq %r10, %rcx
    jl .Lrow_loop

    vzeroupper
    leave
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack, "", @progbits
