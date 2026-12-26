.section .text
.align 16
.globl trmv
.type trmv, @function

trmv:
    # Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rsi, %r12        # L base address
    movq    %rdx, %r13        # x base address
    movq    %rcx, %r14        # y base address
    movq    %rdi, %r15        # n

    # Compute row stride in bytes: n * 8
    leaq    (,%r15,8), %r8    # R8 = row_stride

    # Initialize outer loop pointers
    movq    %r12, %rsi        # RSI = current row start (L)
    movq    %r14, %rdi        # RDI = current y element
    xorq    %rcx, %rcx        # RCX = i = 0

.Louter:
    # Loop while i < n
    cmpq    %rcx, %r15
    jle     .Louter_end       # if i >= n, exit

    # Inner loop length = i + 1
    movq    %rcx, %r9
    incq    %r9               # R9 = i+1

    # Set pointers for inner loop
    movq    %rsi, %r10        # R10 = pointer into current row of L
    movq    %r13, %r11        # R11 = pointer into x

    # Zero vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector iteration count = floor((i+1)/4)
    movq    %r9, %rax
    shrq    $2, %rax          # RAX = (i+1) >> 2
    testq   %rax, %rax
    jz      .Lscalar_remainder

.Lvector_loop:
    # Load 4 doubles from L and x
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %r10
    addq    $32, %r11
    decq    %rax
    jnz     .Lvector_loop

.Lscalar_remainder:
    # Horizontal reduction of YMM0 to scalar in XMM0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd       %xmm1, %xmm0       # add high to low -> [a0+a2, a1+a3]
    vhaddpd      %xmm0, %xmm0, %xmm0  # pairwise add -> [sum, sum]

    # Handle remainder elements (0..3)
    movq    %r9, %rax
    andq    $3, %rax            # RAX = (i+1) & 3
    testq   %rax, %rax
    jz      .Lstore_result

.Lscalar_loop:
    vmovsd  (%r10), %xmm1       # load L element
    vmovsd  (%r11), %xmm2       # load x element
    vmulsd  %xmm2, %xmm1, %xmm1 # multiply
    vaddsd  %xmm1, %xmm0        # accumulate into scalar sum
    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lscalar_loop

.Lstore_result:
    vmovsd  %xmm0, (%rdi)       # store y[i]

    # Advance to next row
    addq    %r8, %rsi           # RSI += row_stride
    addq    $8, %rdi            # RDI += 8 (next y)
    incq    %rcx                # i++
    jmp     .Louter

.Louter_end:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size trmv, .-trmv
