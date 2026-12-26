.section .text
.globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    pushq %r12
    pushq %r13
    movq   %rdx, %r12          # r12 = q
    movq   %rcx, %r13          # r13 = keys

    xorl   %r9d, %r9d          # t = 0

.Lloop_t:
    cmpq   %r12, %r9           # t < q ?
    jge    .Ldone

    movq   (%r13, %r9, 8), %r11 # r11 = keys[t]

    xorq   %rax, %rax          # lo = 0
    movq   %rdi, %rdx          # hi = n

.Lbinary_loop:
    cmpq   %rdx, %rax          # lo < hi ?
    jge    .Lbinary_done

    movq   %rdx, %rcx
    subq   %rax, %rcx          # rcx = hi - lo
    shrq   $1, %rcx
    addq   %rax, %rcx          # rcx = mid

    movq   (%rsi, %rcx, 8), %r10 # r10 = sorted[mid]
    cmpq   %r11, %r10          # sorted[mid] < keys[t] ?
    jl     .Lless_than

    movq   %rcx, %rdx          # hi = mid
    jmp    .Lbinary_loop

.Lless_than:
    leaq   1(%rcx), %rax       # lo = mid + 1
    jmp    .Lbinary_loop

.Lbinary_done:
    movq   %rax, (%r8, %r9, 8) # idx[t] = lo
    incq   %r9
    jmp    .Lloop_t

.Ldone:
    popq   %r13
    popq   %r12
    ret
