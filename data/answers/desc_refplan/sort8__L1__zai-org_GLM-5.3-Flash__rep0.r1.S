# void sort8(long n, long *a)
# Sorts each group of 8 consecutive elements of a[] in ascending order
# using a scalar insertion sort. n is a positive multiple of 8.

    .text
    .globl sort8
    .type  sort8, @function

# Register usage (System V):
#   %rdi = n on entry; becomes group count (n / 8)
#   %rsi = a; advances by 64 bytes per group
#   %rcx = i, index of element being inserted (1..7)
#   %rax = key (element being inserted)
#   %rdx = j, index in the sorted prefix (compared as signed 64-bit)
#   %r8  = temp holding element j
sort8:
    shr     $3, %rdi                # number of groups of 8
    test    %rdi, %rdi
    jz      .Ldone                  # safety: nothing to do if count is 0

.Lgroup_loop:
    mov     $1, %rcx                # i = 1
.Li_loop:
    mov     (%rsi,%rcx,8), %rax     # key = a[i]
    lea     -1(%rcx), %rdx          # j = i - 1
.Lj_loop:
    test    %rdx, %rdx
    js      .Linsert                # j < 0 -> insert at position 0
    mov     (%rsi,%rdx,8), %r8      # r8 = a[j]
    cmp     %rax, %r8
    jle     .Linsert                # a[j] <= key (signed) -> stop shifting
    mov     %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
    dec     %rdx
    jmp     .Lj_loop
.Linsert:
    mov     %rax, 8(%rsi,%rdx,8)    # a[j+1] = key (correct even when j = -1,
                                    # since 8 + rsi + (-1)*8 = rsi)
    inc     %rcx
    cmp     $7, %rcx
    jbe     .Li_loop                # i = 1..7

    add     $64, %rsi               # next group of 8 longs
    dec     %rdi
    jnz     .Lgroup_loop

.Ldone:
    ret

    .size sort8, .-sort8
