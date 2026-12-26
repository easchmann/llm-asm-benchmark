.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # registers:
    # %rdi = n
    # %rsi = a
    # %rdx = out
    movq %rdi, %r10         # n
    movq %rsi, %r11         # a
    movq %rdx, %r12         # out

    testq %r10, %r10
    jle .Lexit              # n <= 0, nothing to do (though n>=1 per spec)

    # zero out accumulator xmm0
    vxorpd %xmm0, %xmm0, %xmm0

    cmpq $4, %r10
    jl .Lscalar             # n < 4, go scalar

    # vectorized loop, process 4 elements per iteration
    movq %r10, %rax
    shrq $2, %rax           # iterations = n / 4
    testq %rax, %rax
    je .Lscalar

.Lvec_loop:
    vmovupd (%r11), %xmm1           # load 4 elements
    vaddpd %xmm0, %xmm1, %xmm1      # add running sum broadcast
    vmovupd %xmm1, (%r12)           # store results

    # update running sum: broadcast last element of xmm1 to xmm0
    vpermilpd $0xFF, %xmm1, %xmm0   # shuffle: broadcast element 3 (last) to all lanes

    addq $32, %r11                  # a += 4*8
    addq $32, %r12                  # out += 4*8
    decq %rax
    jne .Lvec_loop

    # compute remaining elements count
    movq %r10, %rax
    andq $3, %rax                   # n % 4
    testq %rax, %rax
    je .Lexit

    # scalar epilogue for remainder
    movq %rax, %rcx                 # remainder count
    # extract broadcasted sum from xmm0 to scalar register
    vmovq %xmm0, %rax               # low 64 bits (all lanes same)
    movq %rax, %rbx                 # running sum in rbx

.Lscalar_rem:
    movq (%r11), %rax
    addq %rax, %rbx
    movq %rbx, (%r12)
    addq $8, %r11
    addq $8, %r12
    decq %rcx
    jne .Lscalar_rem
    jmp .Lexit

.Lscalar:
    # fully scalar path (n < 4 or after vector loop)
    xorq %rax, %rax                 # running sum = 0
    movq %r10, %rcx                 # count
.Lscalar_loop:
    movq (%r11), %rbx
    addq %rbx, %rax
    movq %rax, (%r12)
    addq $8, %r11
    addq $8, %r12
    decq %rcx
    jne .Lscalar_loop

.Lexit:
    # epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size prefix_sum, .-prefix_sum
