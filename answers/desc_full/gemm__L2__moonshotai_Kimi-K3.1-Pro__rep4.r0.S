.text
.globl gemm
.type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # rdi = number of rows of C/A still to process
    # rsi = nj
    # rdx = nk
    # rcx = current C row
    # r8  = current A row
    # r9  = base of B
    # xmm0 = alpha, xmm1 = beta

    leaq        (, %rsi, 8), %r12       # size of a C/B row in bytes
    vbroadcastsd %xmm1, %ymm1           # beta in all four lanes

.Lrow_loop:
    # Scale the current C row by beta.
    movq        %rcx, %r11
    movq        %rsi, %r10

.Lscale_vector:
    cmpq        $4, %r10
    jb          .Lscale_tail

    vmovupd     (%r11), %ymm2
    vmulpd      %ymm1, %ymm2, %ymm2
    vmovupd     %ymm2, (%r11)

    addq        $32, %r11
    subq        $4, %r10
    jmp         .Lscale_vector

.Lscale_tail:
    testq       %r10, %r10
    jz          .Lscale_done

.Lscale_scalar:
    vmovsd      (%r11), %xmm2
    vmulsd      %xmm1, %xmm2, %xmm2
    vmovsd      %xmm2, (%r11)

    addq        $8, %r11
    decq        %r10
    jnz         .Lscale_scalar

.Lscale_done:
    # Accumulate alpha * A[i,k] * B[k,j] into C[i,j].
    movq        %rdx, %r13              # k counter
    movq        %r9, %rbx               # current B row

.Lk_loop:
    vmovsd      (%r8), %xmm2
    vmulsd      %xmm0, %xmm2, %xmm2     # alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm2

    movq        %rcx, %r11              # current C element
    movq        %rsi, %r10              # elements left in this row

.Lj_vector:
    cmpq        $4, %r10
    jb          .Lj_tail

    vmovupd     (%rbx), %ymm3
    vmovupd     (%r11), %ymm4
    vmulpd      %ymm2, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm4, %ymm4
    vmovupd     %ymm4, (%r11)

    addq        $32, %rbx
    addq        $32, %r11
    subq        $4, %r10
    jmp         .Lj_vector

.Lj_tail:
    testq       %r10, %r10
    jz          .Lj_done

.Lj_scalar:
    vmovsd      (%rbx), %xmm3
    vmovsd      (%r11), %xmm4
    vmulsd      %xmm2, %xmm3, %xmm3
    vaddsd      %xmm3, %xmm4, %xmm4
    vmovsd      %xmm4, (%r11)

    addq        $8, %rbx
    addq        $8, %r11
    decq        %r10
    jnz         .Lj_scalar

.Lj_done:
    # rbx already points to the next B row.
    addq        $8, %r8                 # next element of the A row
    decq        %r13
    jnz         .Lk_loop

    addq        %r12, %rcx              # next C row
    decq        %rdi
    jnz         .Lrow_loop

    vzeroupper
    popq        %r13
    popq        %r12
    popq        %rbx
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
