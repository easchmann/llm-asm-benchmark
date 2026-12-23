.text
.globl trmv
.type trmv, @function

trmv:
    # rdi = n
    # rsi = L (row-major, n x n)
    # rdx = x
    # rcx = y
    #
    # y = L * x where L is lower triangular.
    # For each row i (0 to n-1):
    #   y[i] = sum_{j=0}^{i} L[i][j] * x[j]

    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y

    # Save input registers
    mov r12, rsi              # r12 = L pointer, advances by 8*n each row
    mov r13, rdx              # r13 = x pointer
    mov r14, rcx              # r14 = y pointer
    mov r15, rdi              # r15 = n

    # Row stride in bytes
    lea r8, [rdi*8]           # r8 = 8*n (bytes per row)

    xor r9, r9                # r9 = i (row index), start at 0

.Lrow_loop:
    # r9 = i
    # Number of valid entries in this row: i + 1
    lea r10, [r9 + 1]         # r10 = i + 1

    # Vector part: process j from 0 to min(i+1, (i+1) & ~3)
    # r11 = (i+1) & ~3
    mov r11, r10
    and r11, -4               # r11 = (i+1) rounded down to multiple of 4

    # Initialize scalar accumulator to 0
    vpxor xmm0, xmm0, xmm0

    # If r11 > 0, do vector part
    test r11, r11
    jle .Lscalar_part

    # Vector loop: j = 0, 4, 8, ... while j < r11
    # L[i][j] is at r12 + j*8
    # x[j] is at r13 + j*8

    # Use ymm0 as vector accumulator for the dot product
    vpxor ymm0, ymm0, ymm0
    mov r11, r11              # r11 still holds the limit
    mov r16, $0               # r16 = j offset in elements

.Lvec_loop:
    vmovapd ymm1, [r12 + r16*8]       # L[i][j..j+3]
    vmulpd  ymm1, ymm1, [r13 + r16*8] # * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm1          # accumulate

    add r16, $4
    cmp r16, r11
    jl .Lvec_loop

    # Reduce ymm0 to scalar and add to xmm0
    # ymm0 = [a, b, c, d]
    vmovapd xmm1, ymm0          # xmm1 = lower: a, b
    vextractf128 xmm2, ymm0, 1  # xmm2 = upper: c, d
    vaddpd xmm1, xmm1, xmm2     # xmm1 = a+c, b+d
    vhaddpd xmm1, xmm1, xmm1    # xmm1 = (a+c)+(b+d), (a+c)+(b+d)
    # xmm1 now has the sum in both lanes, we just need one
    vmovsd xmm0, xmm0           # keep lower lane
    vaddsd xmm0, xmm0, xmm1     # add to accumulator
    vzeroupper

.Lscalar_part:
    # Scalar part: j from r11 to i (r10-1)
    # If r11 == r10 (meaning all elements were covered by vector part), skip
    cmp r11, r10
    je .Lstore_y

    # r16 = r11 (starting j for scalar part)
    mov r16, r11

.Lscalar_loop:
    vmovsd xmm2, [r12 + r16*8]   # L[i][j]
    vmulpd xmm2, xmm2, [r13 + r16*8]  # * x[j]
    # Wait, vmulpd works on packed, we want scalar multiply
    # Let me fix: use vmulsd
    # Actually let me redo this properly

.Lscalar_loop2:
    # j = r16
    movsd xmm2, [r12 + r16*8]    # L[i][j]
    mulsd xmm2, [r13 + r16*8]    # * x[j]
    addsd xmm0, xmm2              # accumulate
    inc r16
    cmp r16, r10
    jl .Lscalar_loop2

.Lstore_y:
    movsd [r14 + r9*8], xmm0     # y[i] = sum

    # Advance to next row
    add r12, r8                  # L += 8*n
    inc r9
    cmp r9, r15
    jl .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
.section .note.GNU-stack,"",@progbits
