.globl trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # Use caller-saved registers only: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    mov     %rdi, %r10          # r10 = n
    mov     %rsi, %r11          # r11 = L (will be reused as offset)
    # rdx = x, rcx = y remain unchanged

    mov     %r10, %rax
    shl     $3, %rax            # rax = n * 8 (byte stride between rows)
    mov     %r11, %r9           # r9 = row_ptr = L
    xor     %r8, %r8            # r8 = i = 0

.outer_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar remainder accumulator
    xor     %r11, %r11              # r11 = byte offset j*8 = 0

    mov     %r8, %rdi
    shl     $3, %rdi                # rdi = i * 8
    mov     %rdi, %rsi
    sub     $24, %rsi               # rsi = (i-3)*8 = vector loop limit

.vec_loop:
    cmp     %r11, %rsi
    jl      .vec_loop_end           # if offset > limit, exit vector loop

    vmovupd (%r9,%r11), %ymm1       # load 4 doubles from L row
    vmovupd (%rdx,%r11), %ymm2      # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1     # multiply
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $32, %r11               # offset += 32 bytes (4 doubles)
    jmp     .vec_loop

.vec_loop_end:
    # rdi still holds i*8, use it for scalar loop limit
.scalar_loop:
    cmp     %r11, %rdi
    jl      .scalar_end             # if offset > i*8, exit scalar loop

    vmovsd  (%r9,%r11), %xmm1       # load L[i][j]
    vmovsd  (%rdx,%r11), %xmm2      # load x[j]
    vmulsd  %xmm2, %xmm1, %xmm1     # multiply
    vaddsd  %xmm1, %xmm3, %xmm3     # accumulate in scalar register
    add     $8, %r11                # offset += 8 bytes
    jmp     .scalar_loop

.scalar_end:
    # Horizontal sum of ymm0 (4 lanes)
    vhaddpd %ymm0, %ymm0, %ymm0     # pairwise add in each 128-bit lane
    vextractf128 $0, %ymm0, %xmm0   # extract low 128 bits (contains two partial sums)
    vshufpd $0x01, %xmm0, %xmm0, %xmm1  # swap the two doubles
    vaddpd  %xmm1, %xmm0, %xmm0     # add them -> low 64 bits = sum of 4 lanes
    vaddsd  %xmm3, %xmm0, %xmm0     # add scalar remainder
    vmovsd  %xmm0, (%rcx,%r8,8)     # store y[i]

    inc     %r8                     # i++
    add     %rax, %r9               # row_ptr += n*8
    cmp     %r8, %r10
    jl      .outer_loop             # loop while i < n

    ret
.size trmv, .-trmv
