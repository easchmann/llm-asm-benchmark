    .text
    .globl ni_flattening
    .type ni_flattening, @function

# Constants
    .section .rodata
    .align 8
    .LC0:            .double 1.0
    .LC1:            .double 0.0
    .LC2:            .double 1e-99
    .LC3:            .double 0.85
    .LC4:            .double 0.10
    .LC5:            .double 0.75
    .LC6:            .double 0.50
    .LC7:            .quad 0x3FFFFFFFFFFFFFFF   # Mask to clear sign bit for abs
    .section .text

ni_flattening:
    # System V: rdi = n, rsi = q, rdx = flat
    movq    %rdi, %rcx          # rcx = n
    movq    %rsi, %r10          # r10 = q
    movq    %rdx, %r11          # r11 = flat
    xorl    %eax, %eax          # rax = i = 0

    # Load mask for abs
    movq    .LC7(%rip), %xmm15   # xmm15 = 0x3FFFFFFFFFFFFFFF

.loop:
    cmpq    %rcx, %rax
    jge     .done

    # rdx = q + 7*i*8 = q + 56*i
    movq    %rax, %rdx
    imulq   $56, %rdx
    addq    %r10, %rdx

    # Load p[i-1] at offset 16*1 = 16
    movsd   16(%rdx), %xmm0
    # Load p[i+1] at offset 16*3 = 48
    movsd   48(%rdx), %xmm1
    # d1 = |p[i+1] - p[i-1]|
    subsd   %xmm0, %xmm1
    andpd   %xmm15, %xmm1       # abs
    movapd  %xmm1, %xmm5        # save d1

    # Load p[i-2] at offset 16*0 = 0
    movsd   0(%rdx), %xmm2
    # Load p[i+2] at offset 16*4 = 64
    movsd   64(%rdx), %xmm3
    # d2 = |p[i+2] - p[i-2]|
    subsd   %xmm2, %xmm3
    andpd   %xmm15, %xmm3       # abs

    # denom = max(d2, 1e-99)
    movsd   .LC2(%rip), %xmm4
    maxsd   %xmm4, %xmm3        # xmm3 = max(d2, 1e-99)

    # b = d1 / denom
    # d1 in xmm5, denom in xmm3
    movapd  %xmm5, %xmm0
    divsd   %xmm3, %xmm0        # xmm0 = b

    # Load gamma[i] at offset 16*2 + 4*8 = 32+32 = 64? 
    # Wait, let me recalculate offsets.
    # Cell i starts at q + (i+2)*7 doubles = q + (i+2)*56 bytes.
    # My rdx was q + i*56.
    # So relative to rdx:
    # Cell i-2: -2*56 = -112
    # Cell i-1: -1*56 = -56
    # Cell i:    0
    # Cell i+1: +1*56 = 56
    # Cell i+2: +2*56 = 112
    
    # Let's re-do the offsets based on rdx = q + i*56
    # Cell i-2: rdx - 112
    # Cell i-1: rdx - 56
    # Cell i:   rdx
    # Cell i+1: rdx + 56
    # Cell i+2: rdx + 112

    # Double indices within a cell (0-6):
    # 0: density
    # 1: x-velocity (u)
    # 2: y-velocity
    # 3: z-velocity
    # 4: pressure (p)
    # 5: gamma
    # 6: internal energy

    # Offsets from cell start:
    # p: 4*8 = 32
    # u: 1*8 = 8
    # gamma: 5*8 = 40

    # So:
    # p[i-2]: rdx - 112 + 32 = rdx - 80
    # p[i-1]: rdx - 56 + 32 = rdx - 24
    # p[i]:   rdx + 32
    # p[i+1]: rdx + 56 + 32 = rdx + 88
    # p[i+2]: rdx + 112 + 32 = rdx + 144

    # u[i]:   rdx + 8
    # u[i+1]: rdx + 56 + 8 = rdx + 64

    # gamma[i]: rdx + 40

    # Let's restart the loads with correct offsets.
    # I'll redo the loop logic.
    jmp .done # Break to fix

    # Corrected loop:
.loop2:
    cmpq    %rcx, %rax
    jge     .done

    # rdx = q + i*56
    movq    %rax, %rdx
    imulq   $56, %rdx
    addq    %r10, %rdx

    # Load p[i-1] at rdx - 24
    movsd   -24(%rdx), %xmm0
    # Load p[i+1] at rdx + 88
    movsd   88(%rdx), %xmm1
    subsd   %xmm0, %xmm1
    andpd   %xmm15, %xmm1
    movapd  %xmm1, %xmm5    # d1 in xmm5

    # Load p[i-2] at rdx - 80
    movsd   -80(%rdx), %xmm2
    # Load p[i+2] at rdx + 144
    movsd   144(%rdx), %xmm3
    subsd   %xmm2, %xmm3
    andpd   %xmm15, %xmm3   # d2 in xmm3

    # denom = max(d2, 1e-99)
    movsd   .LC2(%rip), %xmm4
    maxsd   %xmm4, %xmm3    # xmm3 = denom

    # b = d1 / denom
    movapd  %xmm5, %xmm0
    divsd   %xmm3, %xmm0    # xmm0 = b

    # Load gamma[i] at rdx + 40
    movsd   40(%rdx), %xmm2
    # Load p[i] at rdx + 32
    movsd   32(%rdx), %xmm3
    mulsd   %xmm3, %xmm2    # xmm2 = gamma * p

    # z = d1 / (gamma * p)
    # d1 in xmm5, gamma*p in xmm2
    divsd   %xmm2, %xmm5    # Wait, xmm5 is d1, but we want z.
    # Let's use xmm1 for z
    movapd  %xmm5, %xmm1    # xmm1 = d1
    # But xmm2 is gamma*p
    divsd   %xmm2, %xmm1    # xmm1 = z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    # b in xmm0
    movsd   .LC3(%rip), %xmm3  # 0.85
    subsd   %xmm0, %xmm3       # 0.85 - b
    movsd   .LC4(%rip), %xmm2  # 0.10
    divsd   %xmm2, %xmm3       # (0.85 - b) / 0.10
    movsd   .LC0(%rip), %xmm0  # 1.0
    minsd   %xmm3, %xmm0       # min(1, ...)
    movsd   .LC1(%rip), %xmm2  # 0.0
    maxsd   %xmm0, %xmm2       # max(0, ...) -> a in xmm2

    # Load u[i] at rdx + 8
    movsd   8(%rdx), %xmm3
    # Load u[i+1] at rdx + 64
    movsd   64(%rdx), %xmm4
    # Compare u[i+1] < u[i]
    cmpsd   %xmm3, %xmm4
    jnl     .no_flow

    # f = max(a, min(1, (0.75 - z) / 0.50))
    # z in xmm1
    movsd   .LC5(%rip), %xmm0  # 0.75
    subsd   %xmm1, %xmm0       # 0.75 - z
    movsd   .LC6(%rip), %xmm3  # 0.50
    divsd   %xmm3, %xmm0       # (0.75 - z) / 0.50
    movsd   .LC0(%rip), %xmm4  # 1.0
    minsd   %xmm0, %xmm4       # min(1, ...)
    # a in xmm2
    maxsd   %xmm4, %xmm2       # f = max(a, ...) in xmm2
    jmp     .store_f

.no_flow:
    # f = 1.0
    movsd   .LC0(%rip), %xmm2

.store_f:
    # flat[i] = min(1, f)
    # f in xmm2
    movsd   .LC0(%rip), %xmm3  # 1.0
    minsd   %xmm2, %xmm3       # min(1, f)

    # Store to flat + 8*i
    # rax is i
    movq    %rax, %rdx
    salq    $3, %rdx
    addq    %r11, %rdx
    movsd   %xmm3, (%rdx)

    incq    %rax
    jmp     .loop2

.done:
    ret
    .size ni_flattening, .-ni_flattening
