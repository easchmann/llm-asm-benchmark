.text
.globl trmv
.type trmv,@function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = row base pointer (starts at L)
    xorq    %r10, %r10        # r10 = i = 0

.outer_loop:
    cmpq    %r12, %r10
    jge     .done

    xorq    %r8, %r8                  # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0        # vector accumulator

    movq    %r10, %r9
    subq    $3, %r9                   # r9 = i - 3 (signed, may be negative)

.vec_loop:
    cmpq    %r9, %r8
    jg      .vec_done
    vmovupd (%r13,%r8,8), %ymm1
    vmovupd (%rdx,%r8,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r8
    jmp     .vec_loop

.vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # low 64 bits = sum of the 4 lanes

.scalar_loop:
    cmpq    %r10, %r8
    jg      .row_done
    vmovsd  (%r13,%r8,8), %xmm1
    vmovsd  (%rdx,%r8,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r8
    jmp     .scalar_loop

.row_done:
    vmovsd  %xmm0, (%rcx,%r10,8)
    leaq    (%r13,%r12,8), %r13       # advance row pointer by n*8 bytes
    incq    %r10
    jmp     .outer_loop

.done:
    popq    %r13
    popq    %r12
    ret
.size trmv,.-trmv
