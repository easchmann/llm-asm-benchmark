.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %r8
    andq    $-2, %r8                # vector_end = n rounded down to even
    pxor    %xmm2, %xmm2            # carry C = 0 in both 64-bit lanes

.Lvector_loop:
    cmpq    %r8, %rcx
    jae     .Lvector_done

    movdqu  (%rsi,%rcx,8), %xmm0    # [a[i], a[i+1]]
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1               # [0, a[i]]
    paddq   %xmm1, %xmm0            # [a[i], a[i]+a[i+1]]
    paddq   %xmm2, %xmm0            # add the preceding-sum carry
    movdqu  %xmm0, (%rdx,%rcx,8)

    pshufd  $0xee, %xmm0, %xmm2     # broadcast out[i+1] to both lanes
    addq    $2, %rcx
    jmp     .Lvector_loop

.Lvector_done:
    cmpq    %rdi, %rcx
    je      .Ldone                  # even n: no scalar remainder

    movq    %xmm2, %rax             # sum through index i-1 (or zero)
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)

.Ldone:
    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
