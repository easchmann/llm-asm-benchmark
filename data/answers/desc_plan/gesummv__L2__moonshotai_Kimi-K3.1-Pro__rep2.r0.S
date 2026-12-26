        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        # r10 = row stride in bytes (8*n), r11 = rows remaining.
        movq    %rdi, %r11
        leaq    (,%rdi,8), %r10

        # rcx = vectorized byte extent, 8*(n & ~3).
        movq    %rdi, %rcx
        andq    $-4, %rcx
        leaq    (,%rcx,8), %rcx

.Lrow_loop:
        vxorpd  %ymm2, %ymm2, %ymm2       # Accumulator for A*x.
        vxorpd  %ymm3, %ymm3, %ymm3       # Accumulator for B*x.
        xorl    %eax, %eax                # Byte offset within the row.

.Lvector_loop:
        cmpq    %rcx, %rax
        jae     .Lreduce

        vmovupd (%r8,%rax), %ymm4         # Four elements of x.
        vmovupd (%rsi,%rax), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        vmovupd (%rdx,%rax), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $32, %rax
        jmp     .Lvector_loop

.Lreduce:
        # Reduce the four A lanes to one scalar in xmm2.
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        # Reduce the four B lanes to one scalar in xmm3.
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

.Lscalar_tail:
        cmpq    %r10, %rax
        jae     .Lstore_row

        vmovsd  (%r8,%rax), %xmm4
        vmulsd  (%rsi,%rax), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2

        vmulsd  (%rdx,%rax), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        addq    $8, %rax
        jmp     .Lscalar_tail

.Lstore_row:
        # Accumulate into xmm2/xmm3 so alpha and beta remain unchanged
        # for subsequent rows.
        vmulsd  %xmm0, %xmm2, %xmm2
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)

        addq    %r10, %rsi
        addq    %r10, %rdx
        addq    $8, %r9
        decq    %r11
        jnz     .Lrow_loop

        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
