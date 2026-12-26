    .text
    .globl spmv
    .type spmv, @function

# System V x86-64 calling convention:
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# [rsp+8] = y  (7th argument, on stack)

spmv:
    push %rbp
    movq %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    movq 8(%rbp), %rax    # y pointer (7th arg on stack)
    
    # Save pointers to callee-saved registers
    movq %rdx, %r12   # rowptr
    movq %rcx, %r13   # col
    movq %r8, %r14    # val
    movq %r9, %r15    # x
    
    # %rax = y
    # %rdi = nrows
    # %rsi = ncols
    
    xorl %ebx, %ebx      # i = 0
    
.Louter:
    cmpq %rdi, %rbx
    jge .Ldone
    
    # Get rowptr[i] and rowptr[i+1]
    movq (%r12,%rbx,8), %rcx   # rcx = rowptr[i]
    movq 8(%r12,%rbx,8), %r11  # r11 = rowptr[i+1]
    
    # s = 0.0
    xorpd %xmm0, %xmm0
    
    # k = rowptr[i]
    movq %rcx, %r10
    
.Linner:
    cmpq %r11, %r10
    jge .Lendinner
    
    # Get col[k]
    movq (%r13,%r10,8), %r9    # r9 = col[k]
    
    # Load val[k] into xmm1
    movsd 8*(%r14,%r10,1), %xmm1  # val[k]
    
    # Load x[col[k]] into xmm2
    movsd 8*(%r15,%r9,1), %xmm2   # x[col[k]]
    
    # s += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # k++
    incq %r10
    jmp .Linner
    
.Lendinner:
    # y[i] = s
    movsd %xmm0, 8*(%rax,%rbx,1)
    
    # i++
    incq %rbx
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size spmv, .-spmv
