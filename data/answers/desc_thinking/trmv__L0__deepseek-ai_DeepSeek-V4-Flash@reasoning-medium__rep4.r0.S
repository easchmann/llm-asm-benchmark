    .text
    .globl trmv
    .type trmv, @function
trmv:
    # Save callee-saved registers that we use
    pushq %r13
    pushq %r14

    # rdi = n, rsi = L, rdx = x, rcx = y
    movq %rdi, %r9          # r9 = n
    xorl %r8d, %r8d         # i = 0

.Louter:
    cmpq %r9, %r8
    jge .Lend

    # row_base = i * n * 8 (byte offset)
    movq %r8, %rax
    imulq %r9, %rax         # rax = i*n
    shlq $3, %rax           # rax = i*n*8
    leaq (%rsi,%rax), %r10  # r10 = L + i*n*8

    # accumulator = 0
    vxorpd %ymm0, %ymm0, %ymm0

    # if i < 3, only scalar loop
    cmpq $3, %r8
    jl .Lscalar_init

    # Vector loop for j = 0, 4, 8, ... while j+3 <= i
    xorl %r13d, %r13d       # jv = 0
    movq %r8, %r14
    subq $3, %r14           # r14 = i-3

.Lvector:
    cmpq %r14, %r13
    jg .Lvector_done

    vmovupd (%r10,%r13,8), %ymm1   # L[i][jv..jv+3]
    vmovupd (%rdx,%r13,8), %ymm2   # x[jv..jv+3]
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %r13
    jmp .Lvector

.Lvector_done:
    # horizontal reduction of ymm0 to scalar xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # continue with scalar tail from jv
    movq %r13, %r11
    jmp .Lscalar_loop

.Lscalar_init:
    xorl %r11d, %r11d       # j = 0

.Lscalar_loop:
    cmpq %r11, %r8          # while j <= i
    jl .Lstore              # if j > i, done

    movsd (%r10,%r11,8), %xmm1   # L[i][j]
    movsd (%rdx,%r11,8), %xmm2   # x[j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r11
    jmp .Lscalar_loop

.Lstore:
    movsd %xmm0, (%rcx,%r8,8)
    incq %r8
    jmp .Louter

.Lend:
    popq %r14
    popq %r13
    ret

    .size trmv, .-trmv
