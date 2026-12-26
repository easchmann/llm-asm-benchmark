.code64
.text
.global trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r9  = row stride (8*n)
    # r8  = row index i
    # rax = vector loop index j_vec
    # r10 = i+1 (elements in row)
    # r11 = (i+1) & -4  (vector loop limit)
    # ymm0 = accumulator
    # ymm1 = temporary for L vector
    # ymm2 = temporary for x vector
    # xmm0, xmm1, xmm2 = scalar reduction temporaries

    mov     %rdi, %r9          # r9 = n
    shl     $3, %r9            # r9 = 8*n (row stride in bytes)
    xor     %r8, %r8           # i = 0

.row_loop:
    cmp     %rdi, %r8
    jge     .done

    vxorpd  %ymm0, %ymm0, %ymm0     # clear accumulator

    mov     %r8, %r10
    inc     %r10                  # r10 = i+1
    mov     %r10, %r11
    and     $-4, %r11             # r11 = (i+1) & -4

    xor     %rax, %rax             # j_vec = 0

.vector_loop:
    cmp     %r11, %rax
    jge     .vector_done

    vmovupd (%rsi, %rax, 8), %ymm1          # load 4 doubles from L row
    vmovupd (%rdx, %rax, 8), %ymm2          # load 4 doubles from x
    vmulpd  %ymm1, %ymm2, %ymm1             # multiply
    vaddpd  %ymm0, %ymm1, %ymm0             # accumulate
    add     $4, %rax
    jmp     .vector_loop

.vector_done:
    # reduce ymm0 (4 doubles) to scalar in xmm0
    vextractf128 $0, %ymm0, %xmm0   # low 128 bits
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm0, %xmm1, %xmm0     # add two 128-bit vectors (two 64-bit adds)
    vmovhlps %xmm0, %xmm0, %xmm1    # xmm1[63:0] = xmm0[127:64]
    vaddsd  %xmm0, %xmm1, %xmm0     # add low 64 bits

    # scalar loop for remaining columns (j = r11 .. i)
    # r11 already holds start index, r10 = i+1 (limit)
.scalar_loop:
    cmp     %r10, %r11
    jge     .scalar_done

    vmovsd  (%rsi, %r11, 8), %xmm1
    vmovsd  (%rdx, %r11, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    inc     %r11
    jmp     .scalar_loop

.scalar_done:
    vmovsd  %xmm0, (%rcx, %r8, 8)   # store y[i]

    add     %r9, %rsi              # advance to next row (L += 8*n)
    inc     %r8
    jmp     .row_loop

.done:
    vzeroupper
    ret
.size trmv, .-trmv
