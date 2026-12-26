.globl sort8
.text

sort8:
    # rdi = n (multiple of 8), rsi = pointer to a
    shrq $3, %rdi          # number of 8-element groups
    testq %rdi, %rdi
    jz .Ldone

.Lgroup_loop:
    # insertion sort on the 8 elements at (rsi)
    movq $1, %rcx          # i = 1
.Louter:
    cmpq $8, %rcx
    jge .Lnext_group

    movq (%rsi,%rcx,8), %rax   # key = a[i]
    leaq -1(%rcx), %rdx        # j = i - 1

.Linner:
    testq %rdx, %rdx
    js .Lplace_key            # if j < 0, place key
    cmpq (%rsi,%rdx,8), %rax
    jge .Lplace_key           # if key >= a[j], place

    movq (%rsi,%rdx,8), %r8
    movq %r8, 8(%rsi,%rdx,8)  # a[j+1] = a[j]
    decq %rdx
    jmp .Linner

.Lplace_key:
    movq %rax, 8(%rsi,%rdx,8) # a[j+1] = key

    incq %rcx
    jmp .Louter

.Lnext_group:
    addq $64, %rsi            # move to next group
    decq %rdi
    jnz .Lgroup_loop

.Ldone:
    ret
