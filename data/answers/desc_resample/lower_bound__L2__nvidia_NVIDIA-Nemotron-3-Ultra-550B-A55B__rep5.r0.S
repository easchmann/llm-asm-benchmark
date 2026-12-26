.section .text
.global lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   %rdi = n
    #   %rsi = sorted
    #   %rdx = q
    #   %rcx = keys
    #   %r8  = idx
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = sorted
    movq    %rdx, %r14          # r14 = q
    movq    %rcx, %r15          # r15 = keys
    movq    %r8,  %rbx          # rbx = idx

    xorq    %r10, %r10          # t = 0

.loop_keys:
    cmpq    %r10, %r14
    jge     .done_keys

    # Load current key into r11 (caller-saved, safe)
    movq    (%r15,%r10,8), %r11

    # Binary search for this key
    xorq    %rdi, %rdi          # low = 0
    movq    %r12, %rsi          # high = n

.loop_bin:
    cmpq    %rdi, %rsi
    jle     .bin_done           # low >= high -> done

    # mid = (low + high) >> 1
    movq    %rdi, %rax
    addq    %rsi, %rax
    shrq    $1, %rax            # mid

    # Compare sorted[mid] with key
    movq    (%r13,%rax,8), %rdx # sorted[mid]
    cmpq    %r11, %rdx
    jl      .less               # sorted[mid] < key

    # sorted[mid] >= key
    movq    %rax, %rsi          # high = mid
    jmp     .loop_bin

.less:
    leaq    1(%rax), %rdi       # low = mid + 1
    jmp     .loop_bin

.bin_done:
    # low == high is the answer
    movq    %rdi, (%rbx,%r10,8) # idx[t] = low

    incq    %r10
    jmp     .loop_keys

.done_keys:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
