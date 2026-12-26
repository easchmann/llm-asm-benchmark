    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store arguments in callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B
    vmovsd  %xmm0, %xmm12       # alpha (copy to callee-saved XMM)

    # Compute row stride of B in bytes: n*8
    leaq    (,%r13,8), %rax     # n*8
    movq    %rax, %r10          # row stride of B in bytes

    # Outer loop over i = 0 .. m-1
    xorl    %ebx, %ebx          # rbx = i
.Louter_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Pointer to B[i][0]
    movq    %r15, %r11          # base
    imulq   %r10, %rbx, %rdx    # i * row_stride_B
    addq    %rdx, %r11          # r11 = &B[i][0]

    # Step 1: scale B[i][0..n-1] by alpha (vector + tail)
    movq    %r13, %rcx          # j loop counter
    xorl    %esi, %esi          # j = 0

    # Vector part: process 4 doubles at a time
    movq    %rcx, %rdx
    shrq    $2, %rdx            # number of 4-element chunks
    testq   %rdx, %rdx
    jz      .Lscale_tail_prep

    vbroadcastsd %xmm12, %ymm6  # broadcast alpha
.Lscale_vec_loop:
    vmovupd (%r11,%rsi,8), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rsi,8)
    addq    $4, %rsi
    decq    %rdx
    jnz     .Lscale_vec_loop

.Lscale_tail_prep:
    movq    %r13, %rcx
    andq    $3, %rcx            # n % 4
    testq   %rcx, %rcx
    jz      .Lscale_done

.Lscale_tail_loop:
    movsd   (%r11,%rsi,8), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, (%r11,%rsi,8)
    incq    %rsi
    decq    %rcx
    jnz     .Lscale_tail_loop

.Lscale_done:

    # Step 2: for k = 0 .. i-1
    xorl    %edi, %edi          # k = 0
.Lk_loop:
    cmpq    %rbx, %rdi
    jge     .Lnext_i

    # Compute A[k*m + i] -> address A + (k*m + i)*8
    movq    %rdi, %rax
    imulq   %r12, %rax          # k*m
    addq    %rbx, %rax          # k*m + i
    leaq    (%r14,%rax,8), %rdx # &A[k*m + i]
    movsd   (%rdx), %xmm0
    mulsd   %xmm12, %xmm0       # xmm0 = alpha * A[k][i]
    # Keep factor in xmm13 for scalar tail, or broadcast later
    vmovq   %xmm0, %xmm13
    vbroadcastsd %xmm13, %ymm7  # broadcast factor for vector loop

    # Pointer to B[k][0]
    movq    %r15, %rcx          # base
    imulq   %r10, %rdi, %r8     # k * row_stride_B
    addq    %r8, %rcx           # rcx = &B[k][0]

    # Inner loop over j = 0 .. n-1 (vector + tail)
    xorl    %esi, %esi          # j = 0
    movq    %r13, %rdx
    shrq    $2, %rdx            # chunks of 4
    testq   %rdx, %rdx
    jz      .Linner_tail_prep

.Linner_vec_loop:
    vmovupd (%r11,%rsi,8), %ymm0    # B[i][j:j+3]
    vmovupd (%rcx,%rsi,8), %ymm1    # B[k][j:j+3]
    vfmadd231pd %ymm7, %ymm1, %ymm0 # ymm0 += factor * ymm1
    vmovupd %ymm0, (%r11,%rsi,8)
    addq    $4, %rsi
    decq    %rdx
    jnz     .Linner_vec_loop

.Linner_tail_prep:
    movq    %r13, %rdx
    andq    $3, %rdx            # n % 4
    testq   %rdx, %rdx
    jz      .Linner_done

.Linner_tail_loop:
    movsd   (%r11,%rsi,8), %xmm0
    movsd   (%rcx,%rsi,8), %xmm1
    vfmadd231sd %xmm13, %xmm1, %xmm0  # xmm0 += factor * xmm1
    movsd   %xmm0, (%r11,%rsi,8)
    incq    %rsi
    decq    %rdx
    jnz     .Linner_tail_loop

.Linner_done:

    # next k
    incq    %rdi
    jmp     .Lk_loop

.Lnext_i:
    # next i
    incq    %rbx
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
