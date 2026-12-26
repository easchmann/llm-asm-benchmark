.text
.globl trmv
.type trmv, @function

trmv:
    # Arguments:
    #   rdi = n
    #   rsi = L (row-major, lower triangular)
    #   rdx = x
    #   rcx = y

    xor %r8, %r8                # i = 0

.Louter:
    cmp %rdi, %r8               # if i >= n, done
    jge .Ldone

    # Compute pointer to row i of L: L + i*n*8
    mov %r8, %rax
    imul %rdi, %rax             # i * n
    shl $3, %rax                # * 8 (size of double)
    add %rsi, %rax
    mov %rax, %r10              # pL = row pointer

    mov %rdx, %r11              # pX = x

    vxorps %ymm0, %ymm0, %ymm0  # vector accumulator = 0

    xor %r9, %r9                # j = 0

    # Prepare vector loop limit: i - 3
    mov %r8, %rax
    sub $3, %rax                # limit = i - 3

    # If j > limit, skip vector loop
    cmp %rax, %r9
    jg .Ltail

.Lvectorloop:
    # Process 4 columns at once (j, j+1, j+2, j+3)
    vmovupd (%r10), %ymm1       # L[i*n + j .. j+3]
    vmovupd (%r11), %ymm2       # x[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add $32, %r10
    add $32, %r11
    add $4, %r9                 # j += 4

    mov %r8, %rax
    sub $3, %rax
    cmp %rax, %r9
    jle .Lvectorloop

.Ltail:
    # Reduce vector accumulator to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # low 128 + high 128
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal sum

    # Process remaining columns (j <= i)
    cmp %r8, %r9
    jg .Lstore

.Ltailloop:
    vmovsd (%r10), %xmm1        # L[i*n + j]
    vmovsd (%r11), %xmm2        # x[j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %r10
    add $8, %r11
    inc %r9
    cmp %r8, %r9
    jle .Ltailloop

.Lstore:
    vmovsd %xmm0, (%rcx, %r8, 8)  # y[i] = result
    inc %r8
    jmp .Louter

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
