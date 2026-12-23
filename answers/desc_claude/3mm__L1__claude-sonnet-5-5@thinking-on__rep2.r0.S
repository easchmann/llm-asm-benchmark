    .text
    .globl mm3
    .type mm3, @function

# helper: rdi=out, rsi=A, rdx=B, rcx=n, r8=m, r9=p   (out[n x p] = A[n x m] * B[m x p])
mm3_helper:
    pushq %rbx
    pushq %r12
    pushq %r14
    pushq %r15
    movq %r9, %r14
    shlq $3, %r14            # row stride of B/out in bytes
    leaq -3(%r9), %r15       # vector loop limit
.Lh_i:
    testq %rcx, %rcx
    jle .Lh_done
    xorq %r11, %r11
.Lh_zero:
    cmpq %r9, %r11
    jge .Lh_zero_end
    movq $0, (%rdi,%r11,8)
    incq %r11
    jmp .Lh_zero
.Lh_zero_end:
    movq %rdx, %rbx
    movq %r8, %r10
.Lh_k:
    testq %r10, %r10
    jle .Lh_k_end
    vbroadcastsd (%rsi), %ymm1
    xorq %r11, %r11
.Lh_j4:
    cmpq %r15, %r11
    jge .Lh_j1
    vmovupd (%rbx,%r11,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%rdi,%r11,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r11,8)
    addq $4, %r11
    jmp .Lh_j4
.Lh_j1:
    cmpq %r9, %r11
    jge .Lh_j_end
    vmovsd (%rbx,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%rdi,%r11,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%r11,8)
    incq %r11
    jmp .Lh_j1
.Lh_j_end:
    addq %r14, %rbx
    addq $8, %rsi
    decq %r10
    jmp .Lh_k
.Lh_k_end:
    addq %r14, %rdi
    decq %rcx
    jmp .Lh_i
.Lh_done:
    popq %r15
    popq %r14
    popq %r12
    popq %rbx
    ret

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8                # nm at 0(%rsp)
    movq %r9, %r15           # E
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rcx, %r14          # nl
    movq 80(%rsp), %rbx      # F
    movq 104(%rsp), %rbp     # G

    # E = A*B
    movq %rdx, %r8           # nk
    movq %r15, %rdi
    movq 64(%rsp), %rsi
    movq 72(%rsp), %rdx
    movq %r12, %rcx
    movq %r13, %r9
    call mm3_helper

    # F = C*D
    movq %rbx, %rdi
    movq 88(%rsp), %rsi
    movq 96(%rsp), %rdx
    movq %r13, %rcx
    movq (%rsp), %r8
    movq %r14, %r9
    call mm3_helper

    # G = E*F
    movq %rbp, %rdi
    movq %r15, %rsi
    movq %rbx, %rdx
    movq %r12, %rcx
    movq %r13, %r8
    movq %r14, %r9
    call mm3_helper

    vzeroupper
    popq %r8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
