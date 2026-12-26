.section .text
.globl sort8
.type sort8, @function
sort8:
    shr     $3, %rdi            # rdi = number of groups (n/8)
    test    %rdi, %rdi
    jz      .Ldone              # if no groups, return

.Lgroup_loop:
    mov     $1, %rcx            # i = 1
.Louter:
    mov     (%rsi,%rcx,8), %rax     # key = a[i]  (FIXED: was 8(%rsi,%rcx,8))
    lea     -1(%rcx), %rdx          # j = i-1
.Linner:
    test    %rdx, %rdx
    js      .Linsert
    mov     (%rsi,%rdx,8), %r8      # temp = a[j]
    cmp     %rax, %r8               # compare key with a[j] (signed)
    jle     .Linsert                # if a[j] <= key, done
    mov     %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
    dec     %rdx
    jmp     .Linner
.Linsert:
    mov     %rax, 8(%rsi,%rdx,8)    # a[j+1] = key
    inc     %rcx
    cmp     $8, %rcx
    jne     .Louter

    add     $64, %rsi               # advance to next group (8*8=64)
    dec     %rdi
    jnz     .Lgroup_loop

.Ldone:
    ret
.size sort8, .-sort8
