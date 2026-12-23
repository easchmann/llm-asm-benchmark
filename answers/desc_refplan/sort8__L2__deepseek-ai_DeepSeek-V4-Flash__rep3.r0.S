.globl sort8
sort8:
    # rdi = n, rsi = a
    shrq    $3, %rdi          # rdi = n/8 = number of groups
    testq   %rdi, %rdi
    jz      .Ldone

.Lgroup_loop:
    # Insertion sort on 8 consecutive longs pointed to by rsi
    movq    $1, %rcx          # i = 1
.Louter:
    cmpq    $8, %rcx
    jge     .Lnext_group

    movq    (%rsi,%rcx,8), %rax    # key = a[i]
    leaq    -1(%rcx), %rdx          # j = i - 1
.Linner:
    testq   %rdx, %rdx
    js      .Lstore_key             # if j < 0, store
    movq    (%rsi,%rdx,8), %r8
    cmpq    %rax, %r8
    jle     .Lstore_key             # if a[j] <= key, store

    # a[j+1] = a[j]
    movq    %r8, 8(%rsi,%rdx,8)
    decq    %rdx
    jmp     .Linner

.Lstore_key:
    movq    %rax, 8(%rsi,%rdx,8)    # a[j+1] = key

    incq    %rcx
    jmp     .Louter

.Lnext_group:
    addq    $64, %rsi
    decq    %rdi
    jnz     .Lgroup_loop

.Ldone:
    ret
