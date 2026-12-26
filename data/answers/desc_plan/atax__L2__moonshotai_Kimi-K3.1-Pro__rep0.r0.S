        .text
        .globl  atax
        .type   atax, @function

atax:
        pushq   %rbx
        pushq   %r12

        # rbx = row stride in bytes, r12 = n rounded down to a multiple of 4
        leaq    0(,%rsi,8), %rbx
        movq    %rsi, %r12
        andq    $-4, %r12

        # Stage 1: tmp[i] = dot(A[i,:], x)
        movq    %rdx, %r10              # current A row
        xorl    %eax, %eax              # i = 0

.Lstage1_row:
        vxorpd  %ymm0, %ymm0, %ymm0     # dot-product accumulator
        xorl    %r11d, %r11d            # j = 0

.Ldot_vector:
        cmpq    %r12, %r11
        jge     .Ldot_reduce

        vmovupd (%r10,%r11,8), %ymm1
        vmovupd (%rcx,%r11,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        addq    $4, %r11
        jmp     .Ldot_vector

.Ldot_reduce:
        # Sum the high and low 128-bit halves, then the remaining two lanes.
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_tail:
        cmpq    %rsi, %r11
        jge     .Ldot_store

        vmovsd  (%r10,%r11,8), %xmm1
        vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        incq    %r11
        jmp     .Ldot_tail

.Ldot_store:
        vmovsd  %xmm0, (%r9,%rax,8)
        addq    %rbx, %r10
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lstage1_row

        # Stage 2, row 0: initialize y without reading its old contents.
        movq    %rdx, %r10
        vbroadcastsd (%r9), %ymm2        # tmp[0]
        xorl    %r11d, %r11d

.Linit_vector:
        cmpq    %r12, %r11
        jge     .Linit_tail

        vmovupd (%r10,%r11,8), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r8,%r11,8)

        addq    $4, %r11
        jmp     .Linit_vector

.Linit_tail:
        cmpq    %rsi, %r11
        jge     .Linit_done

        vmovsd  (%r10,%r11,8), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%r11,8)

        incq    %r11
        jmp     .Linit_tail

.Linit_done:
        addq    %rbx, %r10
        movq    $1, %rax                # i = 1
        cmpq    %rdi, %rax
        jge     .Ldone

        # Remaining rows: y[j] += A[i,j] * tmp[i]
.Lstage2_row:
        vbroadcastsd (%r9,%rax,8), %ymm2
        xorl    %r11d, %r11d

.Laccum_vector:
        cmpq    %r12, %r11
        jge     .Laccum_tail

        vmovupd (%r10,%r11,8), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd (%r8,%r11,8), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r8,%r11,8)

        addq    $4, %r11
        jmp     .Laccum_vector

.Laccum_tail:
        cmpq    %rsi, %r11
        jge     .Laccum_row_done

        vmovsd  (%r10,%r11,8), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%r8,%r11,8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%r11,8)

        incq    %r11
        jmp     .Laccum_tail

.Laccum_row_done:
        addq    %rbx, %r10
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lstage2_row

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
