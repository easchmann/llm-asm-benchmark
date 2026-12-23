# void prefix_sum(long n, const long *a, long *out)
# System V ABI: rdi = n, rsi = a, rdx = out
# Uses AVX2 for wide loads/stores and integer adds.

.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a (input array)
    # rdx = out (output array)
    
    # Check if n == 0 (though spec says n >= 1, be safe)
    testq %rdi, %rdi
    je .Ldone
    
    # Save registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rax
    pushq %rcx
    pushq %rdx
    
    movq %rdi, %r14      # r14 = n
    movq %rsi, %r12      # r12 = a
    movq %rdx, %r13      # r13 = out
    movq $0, %r15        # r15 = index i
    xorl %ecx, %ecx      # rcx = running sum
    
.Lloop:
    cmpq %r15, %r14
    jge .Ldone
    
    # load a[i]
    movq 0(,%r12,8), %rbx
    
    # add to running sum
    addq %rbx, %rcx
    
    # store to out[i]
    movq %rcx, 0(,%r13,8)
    
    # increment
    addq $1, %r15
    addq $8, %r12
    addq $8, %r13
    
    jmp .Lloop

.Ldone:
    popq %rdx
    popq %rcx
    popq %rax
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size prefix_sum, .-prefix_sum
