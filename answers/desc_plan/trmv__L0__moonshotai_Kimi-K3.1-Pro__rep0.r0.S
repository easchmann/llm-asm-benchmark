    .text
    .globl trmv
    .type trmv, @function
trmv:
    # RAX = row stride in bytes (8 * n).
    movq    %rdi, %rax
    salq    $3, %rax

    # R8 = current row length m = i + 1.
    movl    $1, %r8d

.Lrow_loop:
    movq    %r8, %r9              # Elements remaining in this row.
    movq    %rsi, %r10            # Scan current row of L.
    movq    %rdx, %r11            # Scan x from x[0].
    vxorpd  %ymm0, %ymm0, %ymm0   # Four-lane accumulator.

.Lvector_loop:
    cmpq    $4, %r9
    jb      .Lreduce

    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r9
    jmp     .Lvector_loop

.Lreduce:
    # Add the upper two lanes to the lower two lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining two double-precision lanes.
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_tail:
    testq   %r9, %r9
    je      .Lstore

    vmovsd  (%r10), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r10
    addq    $8, %r11
    decq    %r9
    jmp     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, (%rcx)

    cmpq    %r8, %rdi             # Finished when m == n.
    je      .Ldone

    addq    %rax, %rsi            # Next row of L.
    addq    $8, %rcx              # Next element of y.
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
