    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
    # xmm0=alpha, xmm1=beta

    testq   %rdi, %rdi
    jle     .Ldone                  # if n <= 0, nothing to do (though n >= 1)

    # rax = n & -4  (number of vector columns)
    movq    %rdi, %rax
    andq    $-4, %rax

    # r10 = i (row index)
    xorq    %r10, %r10

    # Precompute row stride in bytes: 8*n -> keep in rbx (but rbx is callee-saved; we need to save/restore)
    pushq   %rbx
    movq    %rdi, %rbx
    shlq    $3, %rbx                # rbx = 8*n

.Lrow_loop:
    cmpq    %r10, %rdi
    jge     .Lrow_enter
    # if i >= n, done
    jmp     .Ldone_pop

.Lrow_enter:
    # zero accumulators
    vxorpd  %ymm2, %ymm2, %ymm2    # A-acc
    vxorpd  %ymm3, %ymm3, %ymm3    # B-acc

    # vector part
    xorq    %r11, %r11              # j = 0
    cmpq    %rax, %r11
    jge     .Lscalar_part

.Lvector_loop:
    # load x[j..j+3]
    vmovupd (%r8, %r11, 8), %ymm4

    # A row[j..j+3] * x
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # B row[j..j+3] * x
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvector_loop

.Lscalar_part:
    # reduce ymm2 and ymm3 to scalars
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovhlps %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2    # xmm2[0] = A-sum

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovhlps %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3    # xmm3[0] = B-sum

    # scalar tail columns
    cmpq    %r11, %rdi
    jle     .Lstore

.Lscalar_tail_loop:
    vmovsd  (%r8, %r11, 8), %xmm4
    vmovsd  (%rsi, %r11, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx, %r11, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    cmpq    %r11, %rdi
    jg      .Lscalar_tail_loop

.Lstore:
    # tmp[i] = A-sum
    vmovsd  %xmm2, (%rcx, %r10, 8)

    # y[i] = alpha*A + beta*B
    vmovsd  %xmm2, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm3, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9, %r10, 8)

    # advance pointers by row stride
    addq    %rbx, %rsi
    addq    %rbx, %rdx

    incq    %r10
    cmpq    %r10, %rdi
    jg      .Lrow_loop

    # done
    popq    %rbx
    vzeroupper
.Ldone:
    ret

.Ldone_pop:
    popq    %rbx
    vzeroupper
    ret

.size gesummv, .-gesummv
