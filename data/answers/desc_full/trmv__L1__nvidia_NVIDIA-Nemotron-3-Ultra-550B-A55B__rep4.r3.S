.globl trmv
.type trmv, @function
trmv:
    .cfi_startproc
    # rdi = n, rsi = L, rdx = x, rcx = y
    # Save callee-saved register for n
    push    %r12
    .cfi_def_cfa_offset 16
    .cfi_offset %r12, -16

    mov     %rdi, %r12          # r12 = n (callee-saved)
    mov     %rsi, %r11          # r11 = L_base
    # rdx = x, rcx = y

    mov     %r12, %r10
    shl     $3, %r10            # r10 = stride = n * 8 (bytes)
    mov     %r11, %r9           # r9 = row_ptr = L_base
    xor     %r8, %r8            # r8 = i = 0

.outer_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar remainder accumulator
    xor     %rax, %rax              # rax = byte offset j*8 = 0

    # Compute loop limits for this row
    # Vector loop while offset <= (i-3)*8  (process 4 elements per iter)
    mov     %r8, %rsi
    sub     $3, %rsi
    shl     $3, %rsi                # rsi = vec_limit = (i-3)*8 (signed)

    # Scalar loop while offset < (i+1)*8  (process remaining incl. diagonal)
    mov     %r8, %rdi
    inc     %rdi
    shl     $3, %rdi                # rdi = scalar_limit = (i+1)*8

    # Vectorized loop
.vector_loop:
    cmp     %rsi, %rax
    jg      .scalar_loop            # signed: if offset > vec_limit, exit vector loop

    vmovupd (%r9, %rax), %ymm1      # load L[i][j..j+3]
    vmovupd (%rdx, %rax), %ymm2     # load x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0 # ymm0 += ymm1 * ymm2
    add     $32, %rax               # offset += 32 (4*8)
    jmp     .vector_loop

# Scalar loop: process remaining elements (j from vector_end to i)
.scalar_loop:
    cmp     %rdi, %rax
    jge     .store_result           # if offset >= scalar_limit, done

    vmovsd  (%r9, %rax), %xmm1      # load L[i][j]
    vmovsd  (%rdx, %rax), %xmm2     # load x[j]
    vfmadd231sd %xmm2, %xmm1, %xmm3 # xmm3 += xmm1 * xmm2
    add     $8, %rax                # offset += 8
    jmp     .scalar_loop

# Horizontal sum of vector accumulator and add scalar remainder
.store_result:
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low -> two partial sums
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> xmm0[0] = sum of 4
    vaddsd  %xmm0, %xmm3, %xmm3     # add scalar remainder
    vmovsd  %xmm3, (%rcx, %r8, 8)   # y[i] = sum

    # Next row
    add     %r10, %r9               # row_ptr += stride
    inc     %r8                     # i++
    cmp     %r12, %r8
    jne     .outer_loop

    pop     %r12
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size trmv, .-trmv
