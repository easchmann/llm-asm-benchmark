.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array)
    # rdx = out (output array)

    movq (%rsi), %rax          # load a[0]
    movq %rax, (%rdx)          # out[0] = a[0]
    cmpq $1, %rdi
    je .Lreturn                # if n == 1, we are done

    leaq -1(%rdi), %rcx        # rcx = n-1 (remaining elements)
    addq $8, %rsi              # advance a to a[1]
    addq $8, %rdx              # advance out to out[1]

    cmpq $4, %rcx
    jl .Ltail                  # if less than 4 elements left, go to tail loop

.Lloop4:                       # process 4 elements per iteration
    movq (%rsi), %r8
    addq %r8, %rax
    movq %rax, (%rdx)

    movq 8(%rsi), %r8
    addq %r8, %rax
    movq %rax, 8(%rdx)

    movq 16(%rsi), %r8
    addq %r8, %rax
    movq %rax, 16(%rdx)

    movq 24(%rsi), %r8
    addq %r8, %rax
    movq %rax, 24(%rdx)

    addq $32, %rsi             # advance pointers by 4*8 = 32 bytes
    addq $32, %rdx
    subq $4, %rcx              # decrease remaining count by 4
    cmpq $4, %rcx
    jge .Lloop4                # continue while at least 4 elements remain

.Ltail:                        # process remaining 1-3 elements
    testq %rcx, %rcx
    jz .Lreturn

.Lloop1:
    movq (%rsi), %r8
    addq %r8, %rax
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jne .Lloop1

.Lreturn:
    ret
.size prefix_sum, .-prefix_sum
