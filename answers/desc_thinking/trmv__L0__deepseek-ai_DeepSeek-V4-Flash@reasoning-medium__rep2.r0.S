.text
.globl trmv
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq %rsi, %r10          # r10 = L
    movq %rdx, %r11          # r11 = x
    # rcx = y, rdi = n

    xorq %r8, %r8            # i = 0
outer_loop:
    cmpq %rdi, %r8           # i < n ?
    jge .done

    # initialize scalar sum to 0
    xorpd %xmm0, %xmm0

    # check if i+1 >= 4 (vectorizable chunk)
    leaq 1(%r8), %rax        # rax = i+1
    cmpq $4, %rax
    jl .scalar_all

    # vector loop setup
    xorq %r9, %r9            # j = 0
    vxorpd %ymm3, %ymm3, %ymm3   # vector accumulator = 0

vector_loop:
    # while j <= i-3
    leaq -3(%r8), %rax       # rax = i-3
    cmpq %r9, %rax
    jl .vector_done          # exit if j > i-3

    # offset = i*n + j
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    leaq (%r10,%rax,8), %rdx
    vmovupd (%rdx), %ymm1    # load L[i*n+j .. i*n+j+3]

    leaq (%r11,%r9,8), %rdx
    vmovupd (%rdx), %ymm2    # load x[j .. j+3]

    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm3, %ymm3

    addq $4, %r9
    jmp vector_loop

vector_done:
    # reduce ymm3 (4 partial sums) to scalar, add to xmm0
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm3, %xmm4, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    addsd %xmm3, %xmm0

    jmp scalar_tail_loop

.scalar_all:
    xorq %r9, %r9            # j = 0

.scalar_tail_loop:
    # j <= i ?
    cmpq %r8, %r9
    jg .inner_done

    # offset = i*n + j
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    leaq (%r10,%rax,8), %rdx
    movsd (%rdx), %xmm1

    leaq (%r11,%r9,8), %rdx
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp scalar_tail_loop

.inner_done:
    # y[i] = xmm0
    leaq (%rcx,%r8,8), %rdx
    movsd %xmm0, (%rdx)

    incq %r8
    jmp outer_loop

.done:
    ret
