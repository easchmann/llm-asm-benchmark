.text
.globl sort8
.type sort8, @function
sort8:
    # Convert the element count to a count of eight-element groups.
    shrq $3, %rdi

.Lgroup:
    # Insertion sort: for i = 1, ..., 7.
    movq $1, %rcx

.Louter:
    cmpq $7, %rcx
    jg .Lgroup_done

    # key = a[i], j = i - 1
    movq (%rsi,%rcx,8), %rax
    leaq -1(%rcx), %rdx

.Linner:
    # Stop if j < 0.
    testq %rdx, %rdx
    js .Lplace

    # Stop unless a[j] > key, using a signed comparison.
    movq (%rsi,%rdx,8), %r8
    cmpq %rax, %r8
    jle .Lplace

    # a[j + 1] = a[j]
    movq %r8, 8(%rsi,%rdx,8)
    decq %rdx
    jmp .Linner

.Lplace:
    # a[j + 1] = key
    movq %rax, 8(%rsi,%rdx,8)
    incq %rcx
    jmp .Louter

.Lgroup_done:
    addq $64, %rsi
    decq %rdi
    jnz .Lgroup
    ret

.size sort8, .-sort8
.section .note.GNU-stack,"",@progbits
