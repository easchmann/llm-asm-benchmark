	.globl lower_bound
	.type lower_bound, @function

lower_bound:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12      # r12 = n
    mov     %rsi, %r13      # r13 = sorted
    mov     %rdx, %r14      # r14 = q
    mov     %rcx, %r15      # r15 = keys
    mov     %r8,  %rbx      # rbx  = idx

    xor     %rcx, %rcx      # t = 0

.Louter:
    cmp     %rcx, %r14
    jae     .Ldone

    # Load key = keys[t]
    mov     (%r15, %rcx, 8), %rax   # rax = keys[t]

    # Initialize binary search: lo = 0, hi = n
    xor     %rdx, %rdx              # lo = 0
    mov     %r12, %r8               # hi = n

.Lbinary:
    cmp     %rdx, %r8               # compute hi - lo
    jle     .Lstore                 # if hi <= lo, exit loop

    # mid = (lo + hi) / 2
    lea     (%rdx, %r8), %r9
    shr     $1, %r9

    # Compare sorted[mid] with key
    mov     (%r13, %r9, 8), %r11    # r11 = sorted[mid]
    cmp     %r11, %rax              # key - sorted[mid]
    jle     .Lgo_hi                 # key <= sorted[mid] => hi = mid

    # key > sorted[mid] => lo = mid + 1
    mov     %r9, %rdx               # lo = mid
    inc     %rdx                    # lo = mid + 1
    jmp     .Lbinary

.Lgo_hi:
    mov     %r9, %r8                # hi = mid
    jmp     .Lbinary

.Lstore:
    mov     %rdx, (%rbx, %rcx, 8)   # idx[t] = lo
    inc     %rcx
    jmp     .Louter

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

	.size lower_bound, .-lower_bound
