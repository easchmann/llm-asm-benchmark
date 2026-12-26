    .text
    .globl  sort8
    .type   sort8, @function
# void sort8(long n, long *a)
#   rdi = n (positive multiple of 8), rsi = a
# Sorts each consecutive group of 8 longs in place, ascending (signed).
sort8:
    shr     $3, %rdi                # rdi = number of groups = n / 8
.Lgroup:
    mov     $1, %ecx                # i = 1 (outer insertion index)
.Louter:
    mov     (%rsi,%rcx,8), %rax     # key = a[i]
    lea     -1(%rcx), %rdx          # j = i - 1
.Linner:
    test    %rdx, %rdx
    js      .Lstore                 # j < 0: key goes at a[0]
    mov     (%rsi,%rdx,8), %r8      # r8 = a[j]
    cmp     %rax, %r8
    jle     .Lstore                 # a[j] <= key (signed): insert after j
    mov     %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
    dec     %rdx                    # j--
    jmp     .Linner
.Lstore:
    mov     %rax, 8(%rsi,%rdx,8)    # a[j+1] = key
    inc     %rcx                    # i++
    cmp     $8, %rcx
    jl      .Louter                 # while i < 8
    add     $64, %rsi               # advance to next group of 8
    dec     %rdi
    jnz     .Lgroup
    ret
    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
