# void sort8(long n, long *a)
# Sorts each consecutive group of 8 signed 64-bit elements in place.
# Uses Batcher's odd-even merge sort network: 19 branchless
# compare-exchange steps, done with cmov.

        .text
        .globl  sort8
        .type   sort8, @function

# CE x, y : x = min(x,y), y = max(x,y)  (signed)
.macro CE x, y
        mov     \x, %r12
        cmp     \y, \x          # flags from x - y
        cmovg   \y, \x          # if x > y: x = y
        cmovg   %r12, \y        #           y = old x
.endm

sort8:
        push    %rbx
        push    %r12

        shr     $3, %rdi        # number of groups
        jz      .Ldone

.Lloop:
        mov     0(%rsi),  %r8
        mov     8(%rsi),  %r9
        mov     16(%rsi), %r10
        mov     24(%rsi), %r11
        mov     32(%rsi), %rax
        mov     40(%rsi), %rcx
        mov     48(%rsi), %rdx
        mov     56(%rsi), %rbx

        # element map: 0=r8 1=r9 2=r10 3=r11 4=rax 5=rcx 6=rdx 7=rbx
        CE      %r8,  %r9       # (0,1)
        CE      %r10, %r11      # (2,3)
        CE      %rax, %rcx      # (4,5)
        CE      %rdx, %rbx      # (6,7)

        CE      %r8,  %r10      # (0,2)
        CE      %r9,  %r11      # (1,3)
        CE      %rax, %rdx      # (4,6)
        CE      %rcx, %rbx      # (5,7)

        CE      %r9,  %r10      # (1,2)
        CE      %rcx, %rdx      # (5,6)

        CE      %r8,  %rax      # (0,4)
        CE      %r9,  %rcx      # (1,5)
        CE      %r10, %rdx      # (2,6)
        CE      %r11, %rbx      # (3,7)

        CE      %r10, %rax      # (2,4)
        CE      %r11, %rcx      # (3,5)

        CE      %r9,  %r10      # (1,2)
        CE      %r11, %rax      # (3,4)
        CE      %rcx, %rdx      # (5,6)

        mov     %r8,  0(%rsi)
        mov     %r9,  8(%rsi)
        mov     %r10, 16(%rsi)
        mov     %r11, 24(%rsi)
        mov     %rax, 32(%rsi)
        mov     %rcx, 40(%rsi)
        mov     %rdx, 48(%rsi)
        mov     %rbx, 56(%rsi)

        add     $64, %rsi
        dec     %rdi
        jnz     .Lloop

.Ldone:
        pop     %r12
        pop     %rbx
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
