    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12

    # rdi = n, rsi = L, rdx = x, rcx = y
    movq %rdi, %r8          # r8 = n
    movq %rsi, %r10         # r10 = row pointer (L)
    movq %r8, %rbx
    shlq $3, %rbx           # rbx = n * 8 (byte step between rows)

    movq $0, %r9            # i = 0

.Lloop_i:
    # m = i + 1
    leaq 1(%r9), %r12       # r12 = m

    # Initialize vector accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0

    # j = 0
    movq $0, %r11

    # If m < 4, skip vector loop
    movq %r12, %rax
    subq $3, %rax           # m - 3
    jle .Lno_vec

.Lvec_loop:
    # Load 4 doubles from L[row + j] and x[j]
    vmovupd (%r10,%r11,8), %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    # acc += L * x
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %r11
    cmpq %rax, %r11
    jl .Lvec_loop

    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits (elements 2,3)
    vaddpd %xmm1, %xmm0, %xmm0      # low + high pairs
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> [sum, sum]
    movsd %xmm0, %xmm3              # scalar_sum = sum

    jmp .Lafter_vec

.Lno_vec:
    xorpd %xmm3, %xmm3      # scalar sum = 0.0

.Lafter_vec:
    # Process tail elements (j < m)
    cmpq %r12, %r11
    jge .Lend_row

.Ltail_loop:
    movsd (%r10,%r11,8), %xmm1   # L[row + j]
    movsd (%rdx,%r11,8), %xmm2   # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    incq %r11
    cmpq %r12, %r11
    jl .Ltail_loop

.Lend_row:
    # y[i] = sum
    movsd %xmm3, (%rcx,%r9,8)

    # Move to next row
    addq %rbx, %r10         # row_ptr += n*8

    incq %r9
    cmpq %r8, %r9
    jl .Lloop_i

    vzeroupper
    popq %r12
    popq %rbx
    ret

    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
