    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %rbp        # n
    mov     %rsi, %r12        # sorted
    mov     %rdx, %r13        # q
    mov     %rcx, %r14        # keys
    mov     %r8,  %r15        # idx

    xor     %r10, %r10        # t = 0
.Lloop_t:
    cmp     %r13, %r10
    jge     .Ldone

    # Load keys[t] into r11
    mov     (%r14,%r10,8), %r11

    # Binary search: lo = 0, hi = n
    xor     %rax, %rax        # lo = 0
    mov     %rbp, %rbx        # hi = n

.Lbinsearch:
    cmp     %rbx, %rax
    jge     .Lstore

    # mid = lo + (hi - lo) / 2
    mov     %rbx, %rcx
    sub     %rax, %rcx
    shr     %rcx              # divide by 2
    add     %rax, %rcx        # rcx = mid

    # if (sorted[mid] < keys[t])
    mov     (%r12,%rcx,8), %rdx
    cmp     %r11, %rdx
    jge     .Lset_hi

    # lo = mid + 1
    lea     1(%rcx), %rax
    jmp     .Lbinsearch

.Lset_hi:
    # hi = mid
    mov     %rcx, %rbx
    jmp     .Lbinsearch

.Lstore:
    mov     %rax, (%r15,%r10,8)
    inc     %r10
    jmp     .Lloop_t

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size lower_bound, .-lower_bound
