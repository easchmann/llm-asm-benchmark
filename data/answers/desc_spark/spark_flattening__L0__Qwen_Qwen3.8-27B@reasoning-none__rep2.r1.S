    .text
    .globl spark_flattening
    .p2align 4
    .type spark_flattening, @function

    .p2align 3
.LC_1e99:
    .double 1e-99

    .p2align 3
.LC_signmask:
    .quad 0x8000000000000000
    .quad 0

spark_flattening:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdx, %r13      # r13 = flat
    movq    %rsi, %r14      # r14 = q
    movq    %rdi, %r12      # r12 = n
    movq    $0, %r15        # r15 = i
    cmpq    $0, %r12
    jle     .Ldone

.Louter:
    movq    %r15, %r8       # r8 = i
    movsd   $1.0, %xmm0     # m = 1.0

    # ii from i-1 to i+1
    movq    %r8, %r9
    subq    $1, %r9         # r9 = ii

.Linner:
    # ii in r9
    movq    %r9, %r10
    imulq   $7, %r10        # r10 = 7 * ii

    # dp = Q(ii+1,PRES) - Q(ii-1,PRES)
    movsd   32(%r14,%r10,1), %xmm1   # Q(ii+1, PRES)
    movsd   18(%r14,%r10,1), %xmm2   # Q(ii-1, PRES)
    subsd   %xmm2, %xmm1             # dp in xmm1

    # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
    movsd   39(%r14,%r10,1), %xmm3   # Q(ii+2, PRES)
    movsd   11(%r14,%r10,1), %xmm4   # Q(ii-2, PRES)
    subsd   %xmm4, %xmm3             # dp2 in xmm3

    # ad = abs(dp)
    cmpsd   $0.0, %xmm1
    jge     .Lad_pos
    movapd  %xmm1, %xmm5
    xorpd   .LC_signmask(%rip), %xmm5
    jmp     .Lad_done
.Lad_pos:
    movsd   %xmm1, %xmm5
.Lad_done:
    # ad in xmm5

    # ad2 = abs(dp2)
    cmpsd   $0.0, %xmm3
    jge     .Lad2_pos
    movapd  %xmm3, %xmm6
    xorpd   .LC_signmask(%rip), %xmm6
    jmp     .Lad2_done
.Lad2_pos:
    movsd   %xmm3, %xmm6
.Lad2_done:
    # ad2 in xmm6

    # denom = ad2 > 1e-99 ? ad2 : 1e-99
    movsd   .LC_1e99(%rip), %xmm7
    cmpsd   %xmm7, %xmm6
    ja      .Ldenom_ad2
    movsd   %xmm7, %xmm6
    jmp     .Ldenom_done
.Ldenom_ad2:
.Ldenom_done:
    # denom in xmm6

    # beta = ad / denom
    movsd   %xmm5, %xmm7
    divsd   %xmm6, %xmm7    # beta in xmm7

    # z = ad / (Q(ii,GAMC) * Q(ii,PRES))
    movsd   26(%r14,%r10,1), %xmm6   # GAMC
    movsd   25(%r14,%r10,1), %xmm8   # PRES
    mulsd   %xmm8, %xmm6
    movsd   %xmm5, %xmm9              # ad
    divsd   %xmm6, %xmm9              # z in xmm9

    # f = (0.85 - beta) / 0.10
    movsd   $0.85, %xmm1
    subsd   %xmm7, %xmm1
    movsd   $0.10, %xmm2
    divsd   %xmm2, %xmm1

    # clamp f to [0, 1]
    cmpsd   $1.0, %xmm1
    jae     .Lf_clamp1
    jmp     .Lf_clamp1_done
.Lf_clamp1:
    movsd   $1.0, %xmm1
.Lf_clamp1_done:
    cmpsd   $0.0, %xmm1
    jle     .Lf_clamp0
    jmp     .Lf_clamp0_done
.Lf_clamp0:
    movsd   $0.0, %xmm1
.Lf_clamp0_done:

    # if (Q(ii+1, VELX) < Q(ii-1, VELX))
    movsd   29(%r14,%r10,1), %xmm2
    movsd   15(%r14,%r10,1), %xmm3
    cmpsd   %xmm3, %xmm2
    jge     .Lelse_branch

    # fz = (0.75 - z) / 0.50
    movsd   $0.75, %xmm4
    subsd   %xmm9, %xmm4
    movsd   $0.50, %xmm5
    divsd   %xmm5, %xmm4

    # clamp fz to [?, 1] -> fz = min(fz, 1.0)
    cmpsd   $1.0, %xmm4
    jae     .Lfz_clamp
    jmp     .Lfz_clamp_done
.Lfz_clamp:
    movsd   $1.0, %xmm4
.Lfz_clamp_done:

    # f = min(f, fz)
    cmpsd   %xmm4, %xmm1
    jbe     .Lf_min
    jmp     .Lf_min_done
.Lf_min:
    movsd   %xmm4, %xmm1
.Lf_min_done:
    jmp     .Linner_end
.Lelse_branch:
    movsd   $1.0, %xmm1

.Linner_end:
    # m = min(m, f)
    cmpsd   %xmm1, %xmm0
    jae     .Lm_update
    jmp     .Lm_done
.Lm_update:
    movsd   %xmm1, %xmm0
.Lm_done:

    addq    $1, %r9
    leaq    2(%r8), %rax
    cmpq    %rax, %r9
    jbe     .Linner

    # flat[i] = m
    movq    %r8, %rax
    movsd   %xmm0, 8(%r13,%rax,8)

    addq    $1, %r15
    cmpq    %r12, %r15
    jb      .Louter

.Ldone:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size spark_flattening, .-spark_flattening
