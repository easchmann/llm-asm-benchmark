.text
.globl trmv
.type trmv, @function

trmv:
    # rdi = n
    # rsi = L (row-major, n x n)
    # rdx = x
    # rcx = y
    #
    # We compute y = L * x where L is lower triangular.
    # For each row i (0 to n-1):
    #   y[i] = sum_{j=0}^{i} L[i][j] * x[j]

    test rdi, rdi
    jle .Ldone

    # rdi = n
    # r12 = L pointer, advances by 8*n each row
    mov r12, rsi
    mov r13, rdi            # r13 = n
    lea r14, [rdi*8]       # r14 = 8*n (row stride in bytes)

    xor r8, r8             # r8 = i (row index)

.Lrow_loop:
    # i = r8
    # Number of valid entries in this row: i + 1
    lea r9, [r8 + 1]       # r9 = i + 1

    # Vector part: process j from 0 to (i+1) aligned to 4
    # r10 = r9 & -4 = (i+1) rounded down to multiple of 4
    and r10, r9, -4

    # Initialize accumulator to 0
    vpxor xmm0, xmm0, xmm0

    # If r10 > 0, do vector part
    test r10, r10
    jle .Lscalar_part

    # Vector loop: j = 0, 4, 8, ... while j < r10
    # L[i][j] is at r12 + j*8
    # x[j] is at rdx + j*8
    vmovapd ymm1, [r12]
    vmulpd ymm1, ymm1, [rdx]
    vaddpd xmm0, xmm0, xmm1
    # Reduce ymm1 to scalar: need to add upper 128 bits
    # Actually, I should accumulate in ymm and reduce at end, 
    # but since we need to add to xmm0, let me do it per iteration.
    
    # Let me restructure: use ymm0 as the vector accumulator
    # and reduce at the end.

    # Actually, for correctness, let me use a different approach:
    # Use ymm0 as accumulator for the vector dot product.
    
    # Clear ymm0
    vpxor ymm0, ymm0, ymm0
    mov r15, 0             # r15 = j offset (in elements, 0, 4, 8, ...)

.Lvec_loop:
    vmovapd ymm1, [r12 + r15*8]       # L[i][j..j+3]
    vmulpd  ymm1, ymm1, [rdx + r15*8] # * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm1          # accumulate

    add r15, $4
    cmp r15, r10
    jl .Lvec_loop

    # Reduce ymm0 to scalar and add to xmm0
    # ymm0 = [a, b, c, d]
    # sum = a + b + c + d
    # Use haddpd approach:
    vhaddpd xmm0, ymm0, ymm0   # Hmm, vhaddpd with ymm operands?
    # vhaddpd works on xmm operands. Let me do it differently.
    
    # Move ymm0 to two xmm registers
    vmovapd xmm1, ymm0          # xmm1 = lower: a, b
    vextractf128 xmm2, ymm0, 1  # xmm2 = upper: c, d
    vaddpd xmm1, xmm1, xmm2     # xmm1 = a+c, b+d
    vhaddpd xmm1, xmm1, xmm1    # xmm1 = (a+c)+(b+d), ...
    vaddpd xmm0, xmm0, xmm1     # add to accumulator
    vzeroupper

.Lscalar_part:
    # Scalar part: j from r10 to i (r9-1)
    # r10 is where vector part stopped
    # If r10 == 0, start from j=0
    # We need to sum L[i][j] * x[j] for j = r10 to i
    
    # If r10 == i+1 (meaning all elements were covered by vector part), skip
    cmp r10, r9
    je .Lstore_y

    # r15 = r10 (starting j for scalar part)
    mov r15, r10

.Lscalar_loop:
    vmulsd xmm2, [r12 + r15*8]   # L[i][j]
    vmulsd xmm2, xmm2, [rdx + r15*8]  # * x[j]
    vaddsd xmm0, xmm0, xmm2       # accumulate
    inc r15
    cmp r15, r9                   # compare with i+1
    jl .Lscalar_loop

.Lstore_y:
    vmovsd [rcx + r8*8], xmm0     # y[i] = sum

    # Advance to next row
    add r12, r14                  # L += 8*n
    inc r8
    cmp r8, r13
    jl .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
.section .note.GNU-stack,"",@progbits
