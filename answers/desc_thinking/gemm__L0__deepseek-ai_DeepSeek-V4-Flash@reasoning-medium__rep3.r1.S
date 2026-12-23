    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %rbx          # C
    movq %r8,  %rbp          # A
    movq %r9,  %r15          # B

    movq %r13, %r11
    andq $-4, %r11           # r11 = nj / 4 * 4

    xorq %r10, %r10          # i = 0

.Li_loop:
    cmpq %r12, %r10
    jge .Ldone

    # row_C = C + i * nj
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %rsi

    # row_A = A + i * nk
    movq %r10, %rax
    imulq %r14, %rax
    leaq (%rbp,%rax,8), %rdi

    # scale C[i, :] by beta
    vbroadcastsd %xmm1, %ymm5
    xorl %ecx, %ecx
    cmpq %r11, %rcx
    jge .Lscale_rem

.Lscale_vec:
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rcx,8)
    addq $4, %rcx
    cmpq %r11, %rcx
    jl .Lscale_vec

.Lscale_rem:
    movq %r11, %rcx
    cmpq %r13, %rcx
    jge .Lscale_done

.Lscale_rem_loop:
    movsd (%rsi,%rcx,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%rsi,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .Lscale_rem_loop

.Lscale_done:
    xorq %r8, %r8            # k = 0

.Lk_loop:
    cmpq %r14, %r8
    jge .Lk_done

    # factor = alpha * A[i * nk + k]
    movsd (%rdi,%r8,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # row_B = B + k * nj
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r9

    xorl %ecx, %ecx
    cmpq %r11, %rcx
    jge .Lk_rem

.Lk_vec:
    vmovupd (%rsi,%rcx,8), %ymm3
    vmovupd (%r9,%rcx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%rsi,%rcx,8)
    addq $4, %rcx
    cmpq %r11, %rcx
    jl .Lk_vec

.Lk_rem:
    movq %r11, %rcx
    cmpq %r13, %rcx
    jge .Lk_inner_done

.Lk_rem_loop:
    movsd (%rsi,%rcx,8), %xmm3
    movsd (%r9,%rcx,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rsi,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .Lk_rem_loop

.Lk_inner_done:
    incq %r8
    jmp .Lk_loop

.Lk_done:
    incq %r10
    jmp .Li_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
