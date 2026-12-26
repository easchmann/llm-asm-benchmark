# void prefix_sum(long n, const long *a, long *out)
# out[i] = a[0] + a[1] + ... + a[i]
#
# GNU assembler, AT&T syntax, x86-64 System V (Linux).
# Uses AVX2 (vpermq / vpblendd), no AVX-512, no calls.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
    .p2align 4

# Register map on entry:
#   %rdi = n   (elements, >= 1)
#   %rsi = a   (input, n longs)
#   %rdx = out (output, n longs, does not overlap a)
prefix_sum:
    movq    %rdi, %rcx                  # rcx = remaining element count
    vpxor   %ymm4, %ymm4, %ymm4         # zero vector (fill for blends)
    vpxor   %ymm5, %ymm5, %ymm5         # vector carry, broadcast: starts at 0
    xorl    %r10d, %r10d                # scalar carry for tail loop: starts at 0

.Lmain:
    cmpq    $8, %rcx                    # process 8 elements per iteration
    jl      .Ltail

    vmovdqu (%rsi),  %ymm0              # a[i+0 .. i+3]
    vmovdqu 32(%rsi), %ymm1             # a[i+4 .. i+7]

    # ---- inclusive prefix scan of ymm0 (4 qwords) ----
    # step 1: add value shifted left by one qword, zero-filling qword lane 0
    vpermq   $0xF9, %ymm0, %ymm2        # lane0<-q1, lane1<-q2, lane2<-q3, lane3<-q3
    vpblendd $0x03, %ymm4, %ymm2, %ymm2 # zero dwords 0,1 => whole qword lane 0
    vpaddq   %ymm2, %ymm0, %ymm0        # [a0, a0+a1, a1+a2, a2+a3]
    # step 2: add value shifted left by two qwords, zero-filling qword lanes 0,1
    vpermq   $0x4E, %ymm0, %ymm2        # lane0<-q2, lane1<-q3, lane2<-q0, lane3<-q1
    vpblendd $0x0F, %ymm4, %ymm2, %ymm2 # zero dwords 0..3 => qword lanes 0,1
    vpaddq   %ymm2, %ymm0, %ymm0        # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # broadcast block total (lane 3) for the next block's offset
    vpermq   $0xFF, %ymm0, %ymm2
    # out[i+0..3] = prefix + carry
    vpaddq   %ymm5, %ymm0, %ymm0
    vmovdqu  %ymm0, (%rdx)

    # offset for second block = carry + first block total
    vpaddq   %ymm5, %ymm2, %ymm3

    # ---- inclusive prefix scan of ymm1 (4 qwords) ----
    vpermq   $0xF9, %ymm1, %ymm2
    vpblendd $0x03, %ymm4, %ymm2, %ymm2
    vpaddq   %ymm2, %ymm1, %ymm1
    vpermq   $0x4E, %ymm1, %ymm2
    vpblendd $0x0F, %ymm4, %ymm2, %ymm2
    vpaddq   %ymm2, %ymm1, %ymm1

    # out[i+4..7] = prefix + offset
    vpaddq   %ymm3, %ymm1, %ymm1
    vmovdqu  %ymm1, 32(%rdx)

    # new carry = value of out[i+7] (broadcast of lane 3)
    vpermq   $0xFF, %ymm1, %ymm5

    addq     $64, %rsi
    addq     $64, %rdx
    subq     $8, %rcx
    jmp      .Lmain

.Ltail:
    # Seed the scalar carry with the running total so far.
    # ymm5 is 0 if the main loop never ran, otherwise it holds a
    # broadcast of the last element written (out[last]), which is
    # exactly the inclusive prefix sum of all processed elements.
    vmovq    %xmm5, %r10

    testq    %rcx, %rcx                 # n is a multiple of 8? then nothing left
    jz       .Ldone
.Ltail_loop:
    movq    (%rsi), %rax
    addq    %rax, %r10                  # running total
    movq    %r10, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
