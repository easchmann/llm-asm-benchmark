.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* rdi = n (count)
       rsi = a (input array)
       rdx = out (output array) */

    xor     %rax, %rax          # running sum = 0
    xor     %rcx, %rcx          # index i = 0

.Lloop:
    cmp     %rdi, %rcx          # compare i with n
    jge     .Ldone              # if i >= n, exit loop

    mov     0(%rsi,%rcx,8), %r8 # load a[i] (64-bit)
    add     %r8, %rax           # running sum += a[i]
    mov     %rax, 0(%rdx,%rcx,8)# store running sum to out[i]

    inc     %rcx                # i++
    jmp     .Lloop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
