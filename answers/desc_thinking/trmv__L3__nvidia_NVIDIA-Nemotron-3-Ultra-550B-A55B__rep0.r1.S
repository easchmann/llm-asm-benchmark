.text
.globl trmv
.type trmv, @function
trmv:
    # RDI = n, RSI = L, RDX = x, RCX = y
    # Compute stride = n * 8 in R11
    mov     %rdi, %r11
    shl     $3, %r11            # R11 = n * 8 (row stride in bytes)

    # R10 = current row base pointer (starts at L)
    mov     %rsi, %r10

    # R8 = row index i
    xor     %r8, %r8

.outer_loop:
    cmp     %rdi, %r8           # if i >= n, exit
    jge     .done

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0 # Vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3 # Scalar accumulator (1 double)

    # R9 = column index j
    xor     %r9, %r9

    # Compute vector loop limit: largest multiple of 4 <= i+1
    lea     1(%r8), %rax        # RAX = i + 1
    and     $-4, %rax           # RAX = vec_limit (multiple of 4)

.vec_loop:
    cmp     %rax, %r9           # if j >= vec_limit, exit vector loop
    jge     .scalar_loop

    # Load 4 doubles from L[i, j..j+3] and x[j..j+3]
    vmovupd (%r10,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2

    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %r9             # j += 4
    jmp     .vec_loop

.scalar_loop:
    cmp     %r8, %r9            # if j > i, exit scalar loop
    jg      .hsum

    # Scalar multiply-accumulate for remainder elements
    vmovsd  (%r10,%r9,8), %xmm1
    vmovsd  (%rdx,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

    inc     %r9                 # j += 1
    jmp     .scalar_loop

.hsum:
    # Horizontal sum of %ymm0 (4 doubles -> 1 double)
    # MUST do this before vaddsd (128-bit op) which zeros upper ymm0 lanes
    vextractf128 $1, %ymm0, %xmm1   # %xmm1 = high 128 bits (lanes 2,3)
    vaddpd       %xmm1, %xmm0, %xmm0 # %xmm0 = [lane0+lane2, lane1+lane3]
    vhaddpd      %xmm0, %xmm0, %xmm0 # %xmm0 = [sum, sum]

    # Add scalar accumulator to the reduced vector sum
    vaddsd  %xmm3, %xmm0, %xmm0

    # Store result y[i]
    vmovsd  %xmm0, (%rcx,%r8,8)

    # Advance to next row
    add     %r11, %r10        # L_row_base += n*8
    inc     %r8               # i += 1
    jmp     .outer_loop

.done:
    vzeroupper                # Clean upper YMM state for SSE compatibility
    ret

.size trmv, .-trmv
