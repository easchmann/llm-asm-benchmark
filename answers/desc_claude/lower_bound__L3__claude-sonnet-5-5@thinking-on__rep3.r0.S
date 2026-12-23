.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    test    %rdx, %rdx
    jle     .Ldone
    push    %rbx
    xor     %r9, %r9                  # i = 0
.Lkeyloop:
    mov     (%rcx,%r9,8), %r10        # key
    xor     %r11, %r11                # base = 0
    mov     %rdi, %rax                # len = n
.Lsearch:
    test    %rax, %rax
    jz      .Lstore
    mov     %rax, %rbx
    shr     $1, %rbx                  # half
    add     %r11, %rbx                # mid = base + half
    cmp     %r10, (%rsi,%rbx,8)       # sorted[mid] - key
    jl      .Lless
    shr     $1, %rax                  # len = half
    jmp     .Lsearch
.Lless:
    lea     1(%rbx), %r11             # base = mid + 1
    mov     %rax, %rbx
    shr     $1, %rbx                  # half
    sub     %rbx, %rax
    dec     %rax                      # len = len - half - 1
    jmp     .Lsearch
.Lstore:
    mov     %r11, (%r8,%r9,8)
    inc     %r9
    cmp     %rdx, %r9
    jl      .Lkeyloop
    pop     %rbx
.Ldone:
    ret
.size lower_bound, .-lower_bound
