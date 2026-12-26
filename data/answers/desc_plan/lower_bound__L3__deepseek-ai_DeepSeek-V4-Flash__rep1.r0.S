.globl lower_bound

.text

lower_bound:
    # Preserve callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save pointers
    movq %rcx, %r12          # r12 = keys
    movq %r8,  %r13          # r13 = idx
    xorl %ecx, %ecx          # rcx = query index = 0

outer_loop:
    cmpq %rdx, %rcx          # rcx vs q
    jge done

    # Load current key
    movq (%r12,%rcx,8), %rax # rax = key

    # Binary search: lo = 0, hi = n
    xorl %r14d, %r14d        # r14 = lo = 0
    movq %rdi, %r15          # r15 = hi = n

inner_loop:
    cmpq %r14, %r15
    jle search_done          # if lo >= hi, done

    # mid = lo + (hi - lo) / 2
    movq %r15, %r11
    subq %r14, %r11          # r11 = hi - lo
    shrq %r11                # r11 = (hi - lo) / 2
    addq %r14, %r11          # r11 = mid

    # Load sorted[mid]
    movq (%rsi,%r11,8), %r10 # r10 = sorted[mid]

    cmpq %rax, %r10
    jl lower_half            # if sorted[mid] < key, go right

    movq %r11, %r15          # hi = mid
    jmp inner_loop

lower_half:
    leaq 1(%r11), %r14       # lo = mid + 1
    jmp inner_loop

search_done:
    # Store result (lo) into idx[rcx]
    movq %r14, (%r13,%rcx,8)
    incq %rcx                # query index++
    jmp outer_loop

done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
