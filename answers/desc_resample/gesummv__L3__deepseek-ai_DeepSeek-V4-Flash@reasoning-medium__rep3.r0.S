.globl gesummv
.text
gesummv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved
    movq %rdi, %r12        # n
    movq %rdx, %r13        # A
    movq %rcx, %r14        # B
    movq %r8, %r15         # tmp (unused)
    movq %r9, %rbx         # x

    # Load y pointer from stack (at original rsp+8, now rsp+48+8=56 after 6 pushes)
    movq 56(%rsp), %r11    # y

    # Allocate space for alpha and beta (16 bytes)
    subq $16, %rsp
    vmovsd %xmm0, (%rsp)   # store alpha
    vmovsd %xmm1, 8(%rsp)  # store beta

    # Initialize row pointers
    movq %r13, %rsi        # rowA = A
    movq %r14, %rdi        # rowB = B

    xorl %ecx, %ecx        # i = 0

.row_loop:
    cmpq %r12, %rcx
    jge .done

    # Clear vector accumulators
    vxorpd %ymm0, %ymm0, %ymm0   # sumA = 0
    vxorpd %ymm1, %ymm1, %ymm1   # sumB = 0

    xorl %r9d, %r9d        # j = 0

    # Vector loop condition: if n >= 4 and j <= n-4
    movq %r12, %rax
    subq $4, %rax
    cmpq %rax, %r9
    jg .vec_done

.vec_loop:
    vmovupd (%rsi), %ymm4        # rowA[j..j+3]
    vmovupd (%rdi), %ymm5        # rowB[j..j+3]
    vmovupd (%rbx,%r9,8), %ymm6  # x[j..j+3]

    vmulpd %ymm4, %ymm6, %ymm4   # rowA * x
    vmulpd %ymm5, %ymm6, %ymm5   # rowB * x
    vaddpd %ymm4, %ymm0, %ymm0   # accumulate A sum
    vaddpd %ymm5, %ymm1, %ymm1   # accumulate B sum

    addq $32, %rsi               # advance rowA by 4 doubles
    addq $32, %rdi               # advance rowB by 4 doubles
    addq $4, %r9                 # j += 4

    movq %r12, %rax
    subq $4, %rax
    cmpq %rax, %r9
    jle .vec_loop

.vec_done:
    # Reduce 4‑lane sums to scalars
    # sumA -> xmm2, sumB -> xmm3
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovapd %xmm0, %xmm2

    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm1, %xmm3, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm3

    # Scalar tail (if any)
    cmpq %r12, %r9
    jge .remainder_done
.rem_loop:
    movsd (%rsi), %xmm4
    movsd (%rdi), %xmm5
    movsd (%rbx,%r9,8), %xmm6
    mulsd %xmm6, %xmm4
    mulsd %xmm6, %xmm5
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm3
    addq $8, %rsi
    addq $8, %rdi
    incq %r9
    cmpq %r12, %r9
    jl .rem_loop
.remainder_done:

    # y[i] = alpha*sumA + beta*sumB
    vmovsd (%rsp), %xmm4      # alpha
    vmovsd 8(%rsp), %xmm5     # beta
    mulsd %xmm2, %xmm4
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r11,%rcx,8)

    incq %rcx                 # i++
    jmp .row_loop

.done:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
