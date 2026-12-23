    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdx, %rbx        # rbx = q
    mov    %rcx, %r12        # r12 = keys
    mov    %r8,  %r13        # r13 = idx
    mov    %rdi, %r14        # r14 = n
    # %rsi = sorted (unchanged)

    xor    %r15, %r15        # t = 0

.Louter:
    cmp    %rbx, %r15
    jge    .Ldone

    mov    (%r12, %r15, 8), %rax   # key = keys[t]
    xor    %rcx, %rcx              # lo = 0
    mov    %r14, %rdx              # hi = n

.Lbs:
    cmp    %rcx, %rdx              # lo < hi?
    jge    .Lbs_done

    # mid = lo + (hi - lo) / 2
    mov    %rdx, %r11
    sub    %rcx, %r11
    shr    $1, %r11
    add    %rcx, %r11              # r11 = mid

    # if sorted[mid] < key -> lo = mid + 1; else hi = mid
    cmp    %rax, (%rsi, %r11, 8)  # sorted[mid] - key
    jae    .Lbs_hi                 # sorted[mid] >= key -> hi = mid
    lea    (%r11, 1), %rcx        # lo = mid + 1
    jmp    .Lbs

.Lbs_hi:
    mov    %r11, %rdx             # hi = mid
    jmp    .Lbs

.Lbs_done:
    mov    %rcx, (%r13, %r15, 8)  # idx[t] = lo
    inc    %r15
    jmp    .Louter

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size lower_bound, .-lower_bound
