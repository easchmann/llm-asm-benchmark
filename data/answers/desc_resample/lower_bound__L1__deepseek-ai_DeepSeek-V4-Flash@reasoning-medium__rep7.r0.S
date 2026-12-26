.globl lower_bound
lower_bound:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to callee-saved registers
    movq %rdi, %rbx       // n
    movq %rsi, %r12       // sorted
    movq %rdx, %r13       // q
    movq %rcx, %r14       // keys
    movq %r8,  %r15       // idx

    xorq %r9, %r9         // t = 0

.Louter:
    cmpq %r13, %r9
    jge .Ldone

    // key = keys[t]
    movq (%r14,%r9,8), %r11

    // low = 0, high = n
    xorl %esi, %esi       // low
    movq %rbx, %rdi       // high

.Linner:
    cmpq %rsi, %rdi
    jle .Linner_end       // if low >= high, exit

    // mid = low + (high - low) / 2
    movq %rdi, %rax
    subq %rsi, %rax
    shrq $1, %rax
    addq %rsi, %rax

    // Access sorted[mid]
    movq %rax, %rdx
    shlq $3, %rdx
    addq %r12, %rdx
    movq (%rdx), %rdx     // sorted[mid]

    cmpq %r11, %rdx
    jge .Lge              // if sorted[mid] >= key

    // sorted[mid] < key → low = mid + 1
    leaq 1(%rax), %rsi
    jmp .Linner

.Lge:
    movq %rax, %rdi       // high = mid
    jmp .Linner

.Linner_end:
    // idx[t] = low
    movq %r9, %rax
    leaq (%r15,%rax,8), %rax
    movq %rsi, (%rax)

    incq %r9
    jmp .Louter

.Ldone:
    // Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
