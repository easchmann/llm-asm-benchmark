.globl cholesky
.text
cholesky:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12          # n
    movq %rsi, %r13          # A
    leaq (,%r12,8), %r9      # stride = n*8 bytes
    xorq %r14, %r14          # k = 0
    movq %r13, %r8           # rowK = A + k*stride (k=0)

.Louter:
    cmpq %r12, %r14
    jge .Ldone_success

    leaq (%r8,%r14,8), %rbx  # &A[k][k]
    vmovsd (%rbx), %xmm0     # xmm0 = A[k][k]

    xorq %rcx, %rcx          # j = 0
    vxorpd %xmm1, %xmm1, %xmm1   # accumulator = 0
.Ldiag_loop:
    cmpq %r14, %rcx
    jge .Ldiag_done
    vmovsd (%r8,%rcx,8), %xmm2    # A[k][j]
    vmulsd %xmm2, %xmm2, %xmm2    # A[k][j]^2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rcx
    jmp .Ldiag_loop
.Ldiag_done:
    vsubsd %xmm1, %xmm0, %xmm0    # xmm0 = A[k][k] - sum

    vxorpd %xmm3, %xmm3, %xmm3
    vcomisd %xmm3, %xmm0          # compare xmm0 to 0
    jbe .Lfail                    # fail if <= 0 or unordered (NaN)

    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx)          # store L[k][k]

    leaq 1(%r14), %r15            # i = k+1
    leaq (%r8,%r9), %r10          # rowI = rowK + stride

.Linner:
    cmpq %r12, %r15
    jge .Linner_done

    leaq (%r10,%r14,8), %r11      # &A[i][k]
    vmovsd (%r11), %xmm4

    xorq %rcx, %rcx
    vxorpd %xmm5, %xmm5, %xmm5
.Linner_sum:
    cmpq %r14, %rcx
    jge .Linner_sum_done
    vmovsd (%r10,%rcx,8), %xmm6   # A[i][j]
    vmovsd (%r8,%rcx,8), %xmm7    # A[k][j]
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    incq %rcx
    jmp .Linner_sum
.Linner_sum_done:
    vsubsd %xmm5, %xmm4, %xmm4     # A[i][k] - sum
    vdivsd %xmm0, %xmm4, %xmm4     # divide by L[k][k]
    vmovsd %xmm4, (%r11)

    incq %r15
    addq %r9, %r10
    jmp .Linner

.Linner_done:
    incq %r14
    addq %r9, %r8
    jmp .Louter

.Ldone_success:
    xorq %rax, %rax
    jmp .Lret

.Lfail:
    leaq 1(%r14), %rax
    jmp .Lret

.Lret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
