.globl sort8
.text

sort8:
    # rdi = n, rsi = a
    shr     $3, %rdi          # number of groups = n / 8
    test    %rdi, %rdi
    jz      .Ldone

.Lgroup_loop:
    # insertion sort for 8 elements starting at (rsi)
    mov     $1, %rcx          # i = 1

.Lfor_i:
    cmp     $8, %rcx
    jge     .Lnext_group

    mov     (%rsi,%rcx,8), %rax   # key = a[i]
    mov     %rcx, %rdx
    dec     %rdx                  # j = i - 1

.Lwhile_j:
    cmp     $0, %rdx
    jl      .Lplace_key

    mov     (%rsi,%rdx,8), %r8
    cmp     %rax, %r8
    jle     .Lplace_key

    # a[j+1] = a[j]
    mov     %r8, 8(%rsi,%rdx,8)
    dec     %rdx
    jmp     .Lwhile_j

.Lplace_key:
    # a[j+1] = key
    mov     %rax, 8(%rsi,%rdx,8)

    inc     %rcx
    jmp     .Lfor_i

.Lnext_group:
    add     $64, %rsi
    dec     %rdi
    jnz     .Lgroup_loop

.Ldone:
    ret
