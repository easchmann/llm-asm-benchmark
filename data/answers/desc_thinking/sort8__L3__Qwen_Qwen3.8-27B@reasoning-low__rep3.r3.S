.text
.globl sort8
sort8:
    # %rdi = n, %rsi = a
    movq %rsi, %rax         # %rax = pointer to start of current group

.Louter:
    # Insertion sort for 8 elements at [%rax .. %rax+56]
    movq $1, %r11           # j = 1
.Linner:
    movq (%rax,%r11,8), %r9    # key = a[j]
    movq %r11, %r10            # k = j
.Lshift:
    decq %r10
    js   .Lplace               # if k < 0, place key
    cmpq (%rax,%r10,8), %r9    # computes key - a[k]
    jge  .Lplace               # if key >= a[k], place key (stop shifting)
    movq (%rax,%r10,8), %r8    # temp = a[k]
    movq %r8, 8(%rax,%r10,8)   # a[k+1] = temp
    jmp  .Lshift
.Lplace:
    movq %r9, 8(%rax,%r10,8)   # a[k+1] = key
    incq %r11
    cmpq $8, %r11
    jb   .Linner

    # Advance to next group
    addq $64, %rax
    subq $8, %rdi
    jne  .Louter
    ret
