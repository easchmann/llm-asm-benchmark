.globl trmv
.type trmv, @function
trmv:
    .cfi_startproc
    # rdi = n, rsi = L, rdx = x, rcx = y
    mov     %rdi, %r10          # r10 = n
    mov     %rsi, %r11          # r11 = L_base
    # rdx = x, rcx = y

    mov     %r10, %rax
    shl     $3, %rax            # rax = stride = n * 8 (bytes)
    mov     %r11, %r9           # r9 = row_ptr = L_base
    xor     %r8, %r8            # r8 = i = 0

.outer_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar remainder accumulator
    xor     %r11, %r11              # r11 = byte offset j*8 = 0

    # Compute loop limits for this row
    mov     %r8, %rdi
    shl     $3, %rdi                # rdi = i * 8 (scalar loop limit in bytes)
    lea     -32(%rdi), %rsi         # rsi = (i-4)*8 (vector loop limit in bytes, signed)

    # Vectorized loop: process 4 doubles per iteration while offset <= (i-4)*8
.vector_loop:
    cmp     %rsi, %r11
    jg      .scalar_loop            # signed: if offset > limit_vec, exit vector loop

    vmovupd (%r9, %r11), %ymm1      # load L[i][j..j+3]
    vmovupd (%rdx, %r11), %ymm2     # load x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0 # ymm0 += ymm1 * ymm2
    add     $32, %r11               # offset += 32 (4*8)
    jmp     .vector_loop

# Scalar loop: process remaining elements (j from vector_end to i)
.scalar_loop:
    cmp     %rdi, %r11
    jge     .store_result           # if offset >= i*8, done

    vmovsd  (%r9, %r11), %xmm1      # load L[i][j]
    vmovsd  (%rdx, %r11), %xmm2     # load x[j]
    vfmadd231sd %xmm2, %xmm1, %xmm3 # xmm3 += xmm1 * xmm2
    add     $8, %r11                # offset += 8
    jmp     .scalar_loop

# Horizontal sum of vector accumulator and add scalar remainder
.store_result:
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low -> two partial sums
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> xmm0[0] = sum of 4
    vaddsd  %xmm0, %xmm3, %xmm3     # add scalar remainder
    vmovsd  %xmm3, (%rcx, %r8, 8)   # y[i] = sum

    # Next row
    add     %rax, %r9               # row_ptr += stride
    inc     %r8                     # i++
    cmp     %r10, %r8
    jne     .outer_loop

    ret
    .cfi_endproc
.size trmv, .-trmv
