.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    movq %rdx, %r9          # r9 = q
    testq %r9, %r9
    jz .Lend                # if q == 0, return

.Louter:
    movq (%rcx), %r11       # key = *keys
    addq $8, %rcx           # keys++

    # binary search in sorted[0..n-1]
    xorl %eax, %eax         # low = 0
    movq %rdi, %rdx         # high = n

.Linner:
    cmpq %rdx, %rax         # low < high ?
    jge .Lstore             # if low >= high, done

    movq %rdx, %r10
    subq %rax, %r10         # r10 = high - low
    shrq $1, %r10           # r10 = (high - low) / 2
    addq %rax, %r10         # r10 = mid

    cmpq %r11, (%rsi,%r10,8)  # sorted[mid] - key
    jl .Lset_low            # if sorted[mid] < key, go to low = mid+1

    # else sorted[mid] >= key, set high = mid
    movq %r10, %rdx
    jmp .Linner

.Lset_low:
    leaq 1(%r10), %rax      # low = mid + 1
    jmp .Linner

.Lstore:
    movq %rax, (%r8)        # *idx = low
    addq $8, %r8            # idx++
    decq %r9
    jnz .Louter

.Lend:
    ret
.size lower_bound, .-lower_bound
