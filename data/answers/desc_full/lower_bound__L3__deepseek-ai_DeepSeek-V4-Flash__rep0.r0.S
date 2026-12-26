/* lower_bound.S */
.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %r12          # n
    movq %rsi, %r13          # sorted
    movq %rdx, %r14          # q
    movq %rcx, %r15          # keys
    movq %r8,  %rbx          # idx

    # Initialize loop counter
    xorl %ebp, %ebp          # i = 0

.Lloop:
    cmpq %r14, %rbp          # if i >= q done
    jge .Ldone

    # Load key into rax
    movq (%r15,%rbp,8), %rax

    # Binary search: left = 0, right = n
    xorl %esi, %esi          # left = 0
    movq %r12, %rdi          # right = n

.Lbinsearch:
    cmpq %rsi, %rdi
    jle .Lfound              # if left >= right, done

    leaq (%rsi,%rdi), %rcx
    shrq %rcx                # mid = (left+right) >> 1

    # Compare sorted[mid] < key ?
    movq (%r13,%rcx,8), %rdx 
    cmpq %rax, %rdx
    jge .Lmove_right

    # sorted[mid] < key -> left = mid + 1
    leaq 1(%rcx), %rsi
    jmp .Lbinsearch

.Lmove_right:
    # sorted[mid] >= key -> right = mid
    movq %rcx, %rdi
    jmp .Lbinsearch

.Lfound:
    # idx[i] = left
    movq %rsi, (%rbx,%rbp,8)

    # Increment i
    incq %rbp
    jmp .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size lower_bound, .-lower_bound
