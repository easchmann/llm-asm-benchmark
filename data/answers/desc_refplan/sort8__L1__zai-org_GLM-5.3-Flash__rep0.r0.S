# void sort8(long n, long *a)
# Sorts each group of 8 consecutive elements of a[] in ascending order
# using a scalar insertion sort. n is a positive multiple of 8.

    .text
    .globl sort8
    .type  sort8, @function

# Register usage (System V):
#   rdi = n on entry; becomes group count (n / 8)
#   rsi = a; advances by 64 bytes per group
#   rcx = i, index of element being inserted (1..7)
#   rax = key (element being inserted)
#   rdx = j, index in the sorted prefix (compared as signed 64-bit)
#   r8  = temp holding element j
sort8:
    mov     rdi, rdi        # (no-op: keep 64-bit semantics explicit)
    shr     rdi, $3         # number of groups of 8
    test    rdi, rdi
    jz      .Ldone          # n == 0 -> nothing to do (n is positive, but be safe)

.Lgroup_loop:
    mov     rcx, $1         # i = 1
.Li_loop:
    mov     rax, [rsi + rcx*8]      # key = a[i]
    lea     rdx, [rcx - 1]          # j = i - 1
.Lj_loop:
    test    rdx, rdx
    js      .Linsert                # j < 0 -> insert at position 0
    mov     r8, [rsi + rdx*8]       # r8 = a[j]
    cmp     r8, rax
    jle     .Linsert                # a[j] <= key (signed) -> stop shifting
    mov     [rsi + rdx*8 + 8], r8   # a[j+1] = a[j]
    dec     rdx
    jmp     .Lj_loop
.Linsert:
    mov     [rsi + rdx*8 + 8], rax  # a[j+1] = key  (also works when j = -1)
    inc     rcx
    cmp     rcx, $7
    jbe     .Li_loop                # i = 1..7

    add     rsi, $64                # next group of 8 longs
    dec     rdi
    jnz     .Lgroup_loop

.Ldone:
    ret

    .size sort8, .-sort8
